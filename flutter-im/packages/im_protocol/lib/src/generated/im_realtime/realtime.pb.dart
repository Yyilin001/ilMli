// This is a generated file - do not edit.
//
// Generated from im_realtime/realtime.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'realtime.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'realtime.pbenum.dart';

enum Envelope_Body {
  clientHello,
  serverHello,
  authenticate,
  authenticated,
  heartbeat,
  heartbeatAck,
  messageAccepted,
  membershipChanged,
  messageWithdrawn,
  messageEdited,
  syncPull,
  syncBatch,
  syncAck,
  resetRequired,
  snapshotAck,
  acknowledged,
  syncSnapshot,
  snapshotManifest,
  snapshotPagePull,
  snapshotPage,
  syncAvailable,
  recordReadReceipt,
  readReceiptRecorded,
  strangerMessagePermissionSet,
  relationshipChanged,
  userBlockChanged,
  memberMuted,
  memberRemovedByModerator,
  listRoomMembers,
  roomMembersPage,
  groupEventPull,
  groupEventPage,
  groupEventSubscribe,
  groupEventSubscribed,
  groupEventUnsubscribe,
  groupEventAvailable,
  userAddPermissionSet,
  readReceiptPreferencesSet,
  listReadReceiptReaders,
  readReceiptReadersPage,
  liveActivityPreferencesSet,
  subscribePresence,
  presenceSubscribed,
  unsubscribePresence,
  subscribeTyping,
  unsubscribeTyping,
  setTypingState,
  typingStateChanged,
  presenceChanged,
  error,
  getLiveActivityPreferences,
  liveActivityPreferences,
  setConversationState,
  conversationStateSet,
  pinnedMessageChanged,
  groupAnnouncementChanged,
  groupRolePermissionsChanged,
  groupMemberRoleChanged,
  getGroupRolePolicyBaseline,
  groupRolePolicyBaseline,
  userRoomDirectoryList,
  userRoomDirectoryPage,
  roomSyncStateBatch,
  roomSyncStateBatchResult,
  accountRoomChangesStart,
  accountRoomChangesReady,
  accountRoomResyncRequired,
  roomLatestVisibleBatch,
  roomLatestVisibleBatchResult,
  authorPresentationDelta,
  authorPresentationEnd,
  authorPresentationEnded,
  personalPreferenceReceipt,
  presencePublicationControl,
  presencePublicationControlled,
  messageSendOperation,
  messageSendOperationRecover,
  messageSendOperationResult,
  realtimeCoverage,
  deviceRoomProgressReport,
  deviceRoomProgressRecorded,
  authorPresentationReceipt,
  authorPresentationReceipted,
  authorPresentationInterests,
  authorPresentationInterestsReceived,
  authorPresentationStart,
  authorPresentationStarted,
  groupEventPullBatch,
  groupEventPageBatch,
  groupEventTailPull,
  groupEventTailPage,
  callCreate,
  callCreated,
  callIncoming,
  callAccept,
  callAccepted,
  callReject,
  callCancel,
  callHangup,
  callEnded,
  callDismissed,
  callMediaUpgradeRequest,
  callMediaUpgradeRequested,
  callMediaUpgradeRespond,
  callMediaUpgradeResponded,
  callMediaDowngrade,
  callMediaDowngraded,
  callRenewMediaGrant,
  callMediaGrantRenewed,
  callSyncActive,
  callActiveState,
  notSet
}

/// Every field below belongs to the current binary protocol contract.
/// All 128-bit UUIDs are encoded as 16-byte RFC 4122 big-endian `bytes`,
/// all SHA-256 digests are encoded as 32-byte raw `bytes`, and all room/personal
/// sync payloads are strongly typed Protobuf messages without embedded JSON.
class Envelope extends $pb.GeneratedMessage {
  factory Envelope({
    $fixnum.Int64? requestId,
    $core.int? protocolVersion,
    ClientHello? clientHello,
    ServerHello? serverHello,
    Authenticate? authenticate,
    Authenticated? authenticated,
    Heartbeat? heartbeat,
    HeartbeatAck? heartbeatAck,
    MessageAccepted? messageAccepted,
    MembershipChanged? membershipChanged,
    MessageWithdrawn? messageWithdrawn,
    MessageEdited? messageEdited,
    SyncPull? syncPull,
    SyncBatch? syncBatch,
    SyncAck? syncAck,
    ResetRequired? resetRequired,
    SnapshotAck? snapshotAck,
    Acknowledged? acknowledged,
    SyncSnapshot? syncSnapshot,
    SnapshotManifest? snapshotManifest,
    SnapshotPagePull? snapshotPagePull,
    SnapshotPage? snapshotPage,
    SyncAvailable? syncAvailable,
    RecordReadReceipt? recordReadReceipt,
    ReadReceiptRecorded? readReceiptRecorded,
    StrangerMessagePermissionSet? strangerMessagePermissionSet,
    RelationshipChanged? relationshipChanged,
    UserBlockChanged? userBlockChanged,
    MemberMuted? memberMuted,
    MemberRemovedByModerator? memberRemovedByModerator,
    ListRoomMembers? listRoomMembers,
    RoomMembersPage? roomMembersPage,
    GroupEventPull? groupEventPull,
    GroupEventPage? groupEventPage,
    GroupEventSubscribe? groupEventSubscribe,
    GroupEventSubscribed? groupEventSubscribed,
    GroupEventUnsubscribe? groupEventUnsubscribe,
    GroupEventAvailable? groupEventAvailable,
    UserAddPermissionSet? userAddPermissionSet,
    ReadReceiptPreferencesSet? readReceiptPreferencesSet,
    ListReadReceiptReaders? listReadReceiptReaders,
    ReadReceiptReadersPage? readReceiptReadersPage,
    LiveActivityPreferencesSet? liveActivityPreferencesSet,
    SubscribePresence? subscribePresence,
    PresenceSubscribed? presenceSubscribed,
    UnsubscribePresence? unsubscribePresence,
    SubscribeTyping? subscribeTyping,
    UnsubscribeTyping? unsubscribeTyping,
    SetTypingState? setTypingState,
    TypingStateChanged? typingStateChanged,
    PresenceChanged? presenceChanged,
    Error? error,
    GetLiveActivityPreferences? getLiveActivityPreferences,
    LiveActivityPreferences? liveActivityPreferences,
    SetConversationState? setConversationState,
    ConversationStateSet? conversationStateSet,
    PinnedMessageChanged? pinnedMessageChanged,
    GroupAnnouncementChanged? groupAnnouncementChanged,
    GroupRolePermissionsChanged? groupRolePermissionsChanged,
    GroupMemberRoleChanged? groupMemberRoleChanged,
    GetGroupRolePolicyBaseline? getGroupRolePolicyBaseline,
    GroupRolePolicyBaseline? groupRolePolicyBaseline,
    UserRoomDirectoryList? userRoomDirectoryList,
    UserRoomDirectoryPage? userRoomDirectoryPage,
    RoomSyncStateBatch? roomSyncStateBatch,
    RoomSyncStateBatchResult? roomSyncStateBatchResult,
    AccountRoomChangesStart? accountRoomChangesStart,
    AccountRoomChangesReady? accountRoomChangesReady,
    AccountRoomResyncRequired? accountRoomResyncRequired,
    RoomLatestVisibleBatch? roomLatestVisibleBatch,
    RoomLatestVisibleBatchResult? roomLatestVisibleBatchResult,
    AuthorPresentationDelta? authorPresentationDelta,
    AuthorPresentationEnd? authorPresentationEnd,
    AuthorPresentationEnded? authorPresentationEnded,
    PersonalPreferenceReceipt? personalPreferenceReceipt,
    PresencePublicationControl? presencePublicationControl,
    PresencePublicationControlled? presencePublicationControlled,
    MessageSendOperation? messageSendOperation,
    MessageSendOperationRecover? messageSendOperationRecover,
    MessageSendOperationResult? messageSendOperationResult,
    RealtimeCoverage? realtimeCoverage,
    DeviceRoomProgressReport? deviceRoomProgressReport,
    DeviceRoomProgressRecorded? deviceRoomProgressRecorded,
    AuthorPresentationReceipt? authorPresentationReceipt,
    AuthorPresentationReceipt? authorPresentationReceipted,
    AuthorPresentationInterests? authorPresentationInterests,
    AuthorPresentationInterests? authorPresentationInterestsReceived,
    AuthorPresentationStart? authorPresentationStart,
    AuthorPresentationStart? authorPresentationStarted,
    GroupEventPullBatch? groupEventPullBatch,
    GroupEventPageBatch? groupEventPageBatch,
    GroupEventTailPull? groupEventTailPull,
    GroupEventTailPage? groupEventTailPage,
    CallCreate? callCreate,
    CallCreated? callCreated,
    CallIncoming? callIncoming,
    CallAccept? callAccept,
    CallAccepted? callAccepted,
    CallReject? callReject,
    CallCancel? callCancel,
    CallHangup? callHangup,
    CallEnded? callEnded,
    CallDismissed? callDismissed,
    CallMediaUpgradeRequest? callMediaUpgradeRequest,
    CallMediaUpgradeRequested? callMediaUpgradeRequested,
    CallMediaUpgradeRespond? callMediaUpgradeRespond,
    CallMediaUpgradeResponded? callMediaUpgradeResponded,
    CallMediaDowngrade? callMediaDowngrade,
    CallMediaDowngraded? callMediaDowngraded,
    CallRenewMediaGrant? callRenewMediaGrant,
    CallMediaGrantRenewed? callMediaGrantRenewed,
    CallSyncActive? callSyncActive,
    CallActiveState? callActiveState,
  }) {
    final result = Envelope._();
    if (requestId != null) result.requestId = requestId;
    if (protocolVersion != null) result.protocolVersion = protocolVersion;
    if (clientHello != null) result.clientHello = clientHello;
    if (serverHello != null) result.serverHello = serverHello;
    if (authenticate != null) result.authenticate = authenticate;
    if (authenticated != null) result.authenticated = authenticated;
    if (heartbeat != null) result.heartbeat = heartbeat;
    if (heartbeatAck != null) result.heartbeatAck = heartbeatAck;
    if (messageAccepted != null) result.messageAccepted = messageAccepted;
    if (membershipChanged != null) result.membershipChanged = membershipChanged;
    if (messageWithdrawn != null) result.messageWithdrawn = messageWithdrawn;
    if (messageEdited != null) result.messageEdited = messageEdited;
    if (syncPull != null) result.syncPull = syncPull;
    if (syncBatch != null) result.syncBatch = syncBatch;
    if (syncAck != null) result.syncAck = syncAck;
    if (resetRequired != null) result.resetRequired = resetRequired;
    if (snapshotAck != null) result.snapshotAck = snapshotAck;
    if (acknowledged != null) result.acknowledged = acknowledged;
    if (syncSnapshot != null) result.syncSnapshot = syncSnapshot;
    if (snapshotManifest != null) result.snapshotManifest = snapshotManifest;
    if (snapshotPagePull != null) result.snapshotPagePull = snapshotPagePull;
    if (snapshotPage != null) result.snapshotPage = snapshotPage;
    if (syncAvailable != null) result.syncAvailable = syncAvailable;
    if (recordReadReceipt != null) result.recordReadReceipt = recordReadReceipt;
    if (readReceiptRecorded != null)
      result.readReceiptRecorded = readReceiptRecorded;
    if (strangerMessagePermissionSet != null)
      result.strangerMessagePermissionSet = strangerMessagePermissionSet;
    if (relationshipChanged != null)
      result.relationshipChanged = relationshipChanged;
    if (userBlockChanged != null) result.userBlockChanged = userBlockChanged;
    if (memberMuted != null) result.memberMuted = memberMuted;
    if (memberRemovedByModerator != null)
      result.memberRemovedByModerator = memberRemovedByModerator;
    if (listRoomMembers != null) result.listRoomMembers = listRoomMembers;
    if (roomMembersPage != null) result.roomMembersPage = roomMembersPage;
    if (groupEventPull != null) result.groupEventPull = groupEventPull;
    if (groupEventPage != null) result.groupEventPage = groupEventPage;
    if (groupEventSubscribe != null)
      result.groupEventSubscribe = groupEventSubscribe;
    if (groupEventSubscribed != null)
      result.groupEventSubscribed = groupEventSubscribed;
    if (groupEventUnsubscribe != null)
      result.groupEventUnsubscribe = groupEventUnsubscribe;
    if (groupEventAvailable != null)
      result.groupEventAvailable = groupEventAvailable;
    if (userAddPermissionSet != null)
      result.userAddPermissionSet = userAddPermissionSet;
    if (readReceiptPreferencesSet != null)
      result.readReceiptPreferencesSet = readReceiptPreferencesSet;
    if (listReadReceiptReaders != null)
      result.listReadReceiptReaders = listReadReceiptReaders;
    if (readReceiptReadersPage != null)
      result.readReceiptReadersPage = readReceiptReadersPage;
    if (liveActivityPreferencesSet != null)
      result.liveActivityPreferencesSet = liveActivityPreferencesSet;
    if (subscribePresence != null) result.subscribePresence = subscribePresence;
    if (presenceSubscribed != null)
      result.presenceSubscribed = presenceSubscribed;
    if (unsubscribePresence != null)
      result.unsubscribePresence = unsubscribePresence;
    if (subscribeTyping != null) result.subscribeTyping = subscribeTyping;
    if (unsubscribeTyping != null) result.unsubscribeTyping = unsubscribeTyping;
    if (setTypingState != null) result.setTypingState = setTypingState;
    if (typingStateChanged != null)
      result.typingStateChanged = typingStateChanged;
    if (presenceChanged != null) result.presenceChanged = presenceChanged;
    if (error != null) result.error = error;
    if (getLiveActivityPreferences != null)
      result.getLiveActivityPreferences = getLiveActivityPreferences;
    if (liveActivityPreferences != null)
      result.liveActivityPreferences = liveActivityPreferences;
    if (setConversationState != null)
      result.setConversationState = setConversationState;
    if (conversationStateSet != null)
      result.conversationStateSet = conversationStateSet;
    if (pinnedMessageChanged != null)
      result.pinnedMessageChanged = pinnedMessageChanged;
    if (groupAnnouncementChanged != null)
      result.groupAnnouncementChanged = groupAnnouncementChanged;
    if (groupRolePermissionsChanged != null)
      result.groupRolePermissionsChanged = groupRolePermissionsChanged;
    if (groupMemberRoleChanged != null)
      result.groupMemberRoleChanged = groupMemberRoleChanged;
    if (getGroupRolePolicyBaseline != null)
      result.getGroupRolePolicyBaseline = getGroupRolePolicyBaseline;
    if (groupRolePolicyBaseline != null)
      result.groupRolePolicyBaseline = groupRolePolicyBaseline;
    if (userRoomDirectoryList != null)
      result.userRoomDirectoryList = userRoomDirectoryList;
    if (userRoomDirectoryPage != null)
      result.userRoomDirectoryPage = userRoomDirectoryPage;
    if (roomSyncStateBatch != null)
      result.roomSyncStateBatch = roomSyncStateBatch;
    if (roomSyncStateBatchResult != null)
      result.roomSyncStateBatchResult = roomSyncStateBatchResult;
    if (accountRoomChangesStart != null)
      result.accountRoomChangesStart = accountRoomChangesStart;
    if (accountRoomChangesReady != null)
      result.accountRoomChangesReady = accountRoomChangesReady;
    if (accountRoomResyncRequired != null)
      result.accountRoomResyncRequired = accountRoomResyncRequired;
    if (roomLatestVisibleBatch != null)
      result.roomLatestVisibleBatch = roomLatestVisibleBatch;
    if (roomLatestVisibleBatchResult != null)
      result.roomLatestVisibleBatchResult = roomLatestVisibleBatchResult;
    if (authorPresentationDelta != null)
      result.authorPresentationDelta = authorPresentationDelta;
    if (authorPresentationEnd != null)
      result.authorPresentationEnd = authorPresentationEnd;
    if (authorPresentationEnded != null)
      result.authorPresentationEnded = authorPresentationEnded;
    if (personalPreferenceReceipt != null)
      result.personalPreferenceReceipt = personalPreferenceReceipt;
    if (presencePublicationControl != null)
      result.presencePublicationControl = presencePublicationControl;
    if (presencePublicationControlled != null)
      result.presencePublicationControlled = presencePublicationControlled;
    if (messageSendOperation != null)
      result.messageSendOperation = messageSendOperation;
    if (messageSendOperationRecover != null)
      result.messageSendOperationRecover = messageSendOperationRecover;
    if (messageSendOperationResult != null)
      result.messageSendOperationResult = messageSendOperationResult;
    if (realtimeCoverage != null) result.realtimeCoverage = realtimeCoverage;
    if (deviceRoomProgressReport != null)
      result.deviceRoomProgressReport = deviceRoomProgressReport;
    if (deviceRoomProgressRecorded != null)
      result.deviceRoomProgressRecorded = deviceRoomProgressRecorded;
    if (authorPresentationReceipt != null)
      result.authorPresentationReceipt = authorPresentationReceipt;
    if (authorPresentationReceipted != null)
      result.authorPresentationReceipted = authorPresentationReceipted;
    if (authorPresentationInterests != null)
      result.authorPresentationInterests = authorPresentationInterests;
    if (authorPresentationInterestsReceived != null)
      result.authorPresentationInterestsReceived =
          authorPresentationInterestsReceived;
    if (authorPresentationStart != null)
      result.authorPresentationStart = authorPresentationStart;
    if (authorPresentationStarted != null)
      result.authorPresentationStarted = authorPresentationStarted;
    if (groupEventPullBatch != null)
      result.groupEventPullBatch = groupEventPullBatch;
    if (groupEventPageBatch != null)
      result.groupEventPageBatch = groupEventPageBatch;
    if (groupEventTailPull != null)
      result.groupEventTailPull = groupEventTailPull;
    if (groupEventTailPage != null)
      result.groupEventTailPage = groupEventTailPage;
    if (callCreate != null) result.callCreate = callCreate;
    if (callCreated != null) result.callCreated = callCreated;
    if (callIncoming != null) result.callIncoming = callIncoming;
    if (callAccept != null) result.callAccept = callAccept;
    if (callAccepted != null) result.callAccepted = callAccepted;
    if (callReject != null) result.callReject = callReject;
    if (callCancel != null) result.callCancel = callCancel;
    if (callHangup != null) result.callHangup = callHangup;
    if (callEnded != null) result.callEnded = callEnded;
    if (callDismissed != null) result.callDismissed = callDismissed;
    if (callMediaUpgradeRequest != null)
      result.callMediaUpgradeRequest = callMediaUpgradeRequest;
    if (callMediaUpgradeRequested != null)
      result.callMediaUpgradeRequested = callMediaUpgradeRequested;
    if (callMediaUpgradeRespond != null)
      result.callMediaUpgradeRespond = callMediaUpgradeRespond;
    if (callMediaUpgradeResponded != null)
      result.callMediaUpgradeResponded = callMediaUpgradeResponded;
    if (callMediaDowngrade != null)
      result.callMediaDowngrade = callMediaDowngrade;
    if (callMediaDowngraded != null)
      result.callMediaDowngraded = callMediaDowngraded;
    if (callRenewMediaGrant != null)
      result.callRenewMediaGrant = callRenewMediaGrant;
    if (callMediaGrantRenewed != null)
      result.callMediaGrantRenewed = callMediaGrantRenewed;
    if (callSyncActive != null) result.callSyncActive = callSyncActive;
    if (callActiveState != null) result.callActiveState = callActiveState;
    return result;
  }

  Envelope._();

  factory Envelope.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Envelope()..mergeFromBuffer(data, registry);
  factory Envelope.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Envelope()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Envelope_Body> _Envelope_BodyByTag = {
    10: Envelope_Body.clientHello,
    11: Envelope_Body.serverHello,
    12: Envelope_Body.authenticate,
    13: Envelope_Body.authenticated,
    14: Envelope_Body.heartbeat,
    15: Envelope_Body.heartbeatAck,
    21: Envelope_Body.messageAccepted,
    23: Envelope_Body.membershipChanged,
    25: Envelope_Body.messageWithdrawn,
    29: Envelope_Body.messageEdited,
    30: Envelope_Body.syncPull,
    31: Envelope_Body.syncBatch,
    32: Envelope_Body.syncAck,
    33: Envelope_Body.resetRequired,
    34: Envelope_Body.snapshotAck,
    35: Envelope_Body.acknowledged,
    36: Envelope_Body.syncSnapshot,
    37: Envelope_Body.snapshotManifest,
    38: Envelope_Body.snapshotPagePull,
    39: Envelope_Body.snapshotPage,
    40: Envelope_Body.syncAvailable,
    41: Envelope_Body.recordReadReceipt,
    42: Envelope_Body.readReceiptRecorded,
    46: Envelope_Body.strangerMessagePermissionSet,
    48: Envelope_Body.relationshipChanged,
    50: Envelope_Body.userBlockChanged,
    54: Envelope_Body.memberMuted,
    56: Envelope_Body.memberRemovedByModerator,
    59: Envelope_Body.listRoomMembers,
    60: Envelope_Body.roomMembersPage,
    61: Envelope_Body.groupEventPull,
    62: Envelope_Body.groupEventPage,
    63: Envelope_Body.groupEventSubscribe,
    64: Envelope_Body.groupEventSubscribed,
    65: Envelope_Body.groupEventUnsubscribe,
    66: Envelope_Body.groupEventAvailable,
    75: Envelope_Body.userAddPermissionSet,
    77: Envelope_Body.readReceiptPreferencesSet,
    78: Envelope_Body.listReadReceiptReaders,
    79: Envelope_Body.readReceiptReadersPage,
    81: Envelope_Body.liveActivityPreferencesSet,
    82: Envelope_Body.subscribePresence,
    83: Envelope_Body.presenceSubscribed,
    84: Envelope_Body.unsubscribePresence,
    85: Envelope_Body.subscribeTyping,
    86: Envelope_Body.unsubscribeTyping,
    87: Envelope_Body.setTypingState,
    88: Envelope_Body.typingStateChanged,
    89: Envelope_Body.presenceChanged,
    90: Envelope_Body.error,
    91: Envelope_Body.getLiveActivityPreferences,
    92: Envelope_Body.liveActivityPreferences,
    93: Envelope_Body.setConversationState,
    94: Envelope_Body.conversationStateSet,
    98: Envelope_Body.pinnedMessageChanged,
    100: Envelope_Body.groupAnnouncementChanged,
    102: Envelope_Body.groupRolePermissionsChanged,
    104: Envelope_Body.groupMemberRoleChanged,
    107: Envelope_Body.getGroupRolePolicyBaseline,
    108: Envelope_Body.groupRolePolicyBaseline,
    111: Envelope_Body.userRoomDirectoryList,
    112: Envelope_Body.userRoomDirectoryPage,
    113: Envelope_Body.roomSyncStateBatch,
    114: Envelope_Body.roomSyncStateBatchResult,
    115: Envelope_Body.accountRoomChangesStart,
    116: Envelope_Body.accountRoomChangesReady,
    118: Envelope_Body.accountRoomResyncRequired,
    119: Envelope_Body.roomLatestVisibleBatch,
    120: Envelope_Body.roomLatestVisibleBatchResult,
    121: Envelope_Body.authorPresentationDelta,
    122: Envelope_Body.authorPresentationEnd,
    123: Envelope_Body.authorPresentationEnded,
    124: Envelope_Body.personalPreferenceReceipt,
    125: Envelope_Body.presencePublicationControl,
    126: Envelope_Body.presencePublicationControlled,
    127: Envelope_Body.messageSendOperation,
    128: Envelope_Body.messageSendOperationRecover,
    129: Envelope_Body.messageSendOperationResult,
    130: Envelope_Body.realtimeCoverage,
    131: Envelope_Body.deviceRoomProgressReport,
    132: Envelope_Body.deviceRoomProgressRecorded,
    133: Envelope_Body.authorPresentationReceipt,
    134: Envelope_Body.authorPresentationReceipted,
    135: Envelope_Body.authorPresentationInterests,
    136: Envelope_Body.authorPresentationInterestsReceived,
    137: Envelope_Body.authorPresentationStart,
    138: Envelope_Body.authorPresentationStarted,
    139: Envelope_Body.groupEventPullBatch,
    140: Envelope_Body.groupEventPageBatch,
    141: Envelope_Body.groupEventTailPull,
    142: Envelope_Body.groupEventTailPage,
    150: Envelope_Body.callCreate,
    151: Envelope_Body.callCreated,
    152: Envelope_Body.callIncoming,
    153: Envelope_Body.callAccept,
    154: Envelope_Body.callAccepted,
    155: Envelope_Body.callReject,
    156: Envelope_Body.callCancel,
    157: Envelope_Body.callHangup,
    158: Envelope_Body.callEnded,
    159: Envelope_Body.callDismissed,
    160: Envelope_Body.callMediaUpgradeRequest,
    161: Envelope_Body.callMediaUpgradeRequested,
    162: Envelope_Body.callMediaUpgradeRespond,
    163: Envelope_Body.callMediaUpgradeResponded,
    164: Envelope_Body.callMediaDowngrade,
    165: Envelope_Body.callMediaDowngraded,
    166: Envelope_Body.callRenewMediaGrant,
    167: Envelope_Body.callMediaGrantRenewed,
    168: Envelope_Body.callSyncActive,
    169: Envelope_Body.callActiveState,
    0: Envelope_Body.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Envelope',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: Envelope.$_createMessage)
    ..oo(0, [
      10,
      11,
      12,
      13,
      14,
      15,
      21,
      23,
      25,
      29,
      30,
      31,
      32,
      33,
      34,
      35,
      36,
      37,
      38,
      39,
      40,
      41,
      42,
      46,
      48,
      50,
      54,
      56,
      59,
      60,
      61,
      62,
      63,
      64,
      65,
      66,
      75,
      77,
      78,
      79,
      81,
      82,
      83,
      84,
      85,
      86,
      87,
      88,
      89,
      90,
      91,
      92,
      93,
      94,
      98,
      100,
      102,
      104,
      107,
      108,
      111,
      112,
      113,
      114,
      115,
      116,
      118,
      119,
      120,
      121,
      122,
      123,
      124,
      125,
      126,
      127,
      128,
      129,
      130,
      131,
      132,
      133,
      134,
      135,
      136,
      137,
      138,
      139,
      140,
      141,
      142,
      150,
      151,
      152,
      153,
      154,
      155,
      156,
      157,
      158,
      159,
      160,
      161,
      162,
      163,
      164,
      165,
      166,
      167,
      168,
      169
    ])
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'requestId', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(2, _omitFieldNames ? '' : 'protocolVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..aOM<ClientHello>(10, _omitFieldNames ? '' : 'clientHello',
        subBuilder: ClientHello.$_createMessage)
    ..aOM<ServerHello>(11, _omitFieldNames ? '' : 'serverHello',
        subBuilder: ServerHello.$_createMessage)
    ..aOM<Authenticate>(12, _omitFieldNames ? '' : 'authenticate',
        subBuilder: Authenticate.$_createMessage)
    ..aOM<Authenticated>(13, _omitFieldNames ? '' : 'authenticated',
        subBuilder: Authenticated.$_createMessage)
    ..aOM<Heartbeat>(14, _omitFieldNames ? '' : 'heartbeat',
        subBuilder: Heartbeat.$_createMessage)
    ..aOM<HeartbeatAck>(15, _omitFieldNames ? '' : 'heartbeatAck',
        subBuilder: HeartbeatAck.$_createMessage)
    ..aOM<MessageAccepted>(21, _omitFieldNames ? '' : 'messageAccepted',
        subBuilder: MessageAccepted.$_createMessage)
    ..aOM<MembershipChanged>(23, _omitFieldNames ? '' : 'membershipChanged',
        subBuilder: MembershipChanged.$_createMessage)
    ..aOM<MessageWithdrawn>(25, _omitFieldNames ? '' : 'messageWithdrawn',
        subBuilder: MessageWithdrawn.$_createMessage)
    ..aOM<MessageEdited>(29, _omitFieldNames ? '' : 'messageEdited',
        subBuilder: MessageEdited.$_createMessage)
    ..aOM<SyncPull>(30, _omitFieldNames ? '' : 'syncPull',
        subBuilder: SyncPull.$_createMessage)
    ..aOM<SyncBatch>(31, _omitFieldNames ? '' : 'syncBatch',
        subBuilder: SyncBatch.$_createMessage)
    ..aOM<SyncAck>(32, _omitFieldNames ? '' : 'syncAck',
        subBuilder: SyncAck.$_createMessage)
    ..aOM<ResetRequired>(33, _omitFieldNames ? '' : 'resetRequired',
        subBuilder: ResetRequired.$_createMessage)
    ..aOM<SnapshotAck>(34, _omitFieldNames ? '' : 'snapshotAck',
        subBuilder: SnapshotAck.$_createMessage)
    ..aOM<Acknowledged>(35, _omitFieldNames ? '' : 'acknowledged',
        subBuilder: Acknowledged.$_createMessage)
    ..aOM<SyncSnapshot>(36, _omitFieldNames ? '' : 'syncSnapshot',
        subBuilder: SyncSnapshot.$_createMessage)
    ..aOM<SnapshotManifest>(37, _omitFieldNames ? '' : 'snapshotManifest',
        subBuilder: SnapshotManifest.$_createMessage)
    ..aOM<SnapshotPagePull>(38, _omitFieldNames ? '' : 'snapshotPagePull',
        subBuilder: SnapshotPagePull.$_createMessage)
    ..aOM<SnapshotPage>(39, _omitFieldNames ? '' : 'snapshotPage',
        subBuilder: SnapshotPage.$_createMessage)
    ..aOM<SyncAvailable>(40, _omitFieldNames ? '' : 'syncAvailable',
        subBuilder: SyncAvailable.$_createMessage)
    ..aOM<RecordReadReceipt>(41, _omitFieldNames ? '' : 'recordReadReceipt',
        subBuilder: RecordReadReceipt.$_createMessage)
    ..aOM<ReadReceiptRecorded>(42, _omitFieldNames ? '' : 'readReceiptRecorded',
        subBuilder: ReadReceiptRecorded.$_createMessage)
    ..aOM<StrangerMessagePermissionSet>(
        46, _omitFieldNames ? '' : 'strangerMessagePermissionSet',
        subBuilder: StrangerMessagePermissionSet.$_createMessage)
    ..aOM<RelationshipChanged>(48, _omitFieldNames ? '' : 'relationshipChanged',
        subBuilder: RelationshipChanged.$_createMessage)
    ..aOM<UserBlockChanged>(50, _omitFieldNames ? '' : 'userBlockChanged',
        subBuilder: UserBlockChanged.$_createMessage)
    ..aOM<MemberMuted>(54, _omitFieldNames ? '' : 'memberMuted',
        subBuilder: MemberMuted.$_createMessage)
    ..aOM<MemberRemovedByModerator>(
        56, _omitFieldNames ? '' : 'memberRemovedByModerator',
        subBuilder: MemberRemovedByModerator.$_createMessage)
    ..aOM<ListRoomMembers>(59, _omitFieldNames ? '' : 'listRoomMembers',
        subBuilder: ListRoomMembers.$_createMessage)
    ..aOM<RoomMembersPage>(60, _omitFieldNames ? '' : 'roomMembersPage',
        subBuilder: RoomMembersPage.$_createMessage)
    ..aOM<GroupEventPull>(61, _omitFieldNames ? '' : 'groupEventPull',
        subBuilder: GroupEventPull.$_createMessage)
    ..aOM<GroupEventPage>(62, _omitFieldNames ? '' : 'groupEventPage',
        subBuilder: GroupEventPage.$_createMessage)
    ..aOM<GroupEventSubscribe>(63, _omitFieldNames ? '' : 'groupEventSubscribe',
        subBuilder: GroupEventSubscribe.$_createMessage)
    ..aOM<GroupEventSubscribed>(
        64, _omitFieldNames ? '' : 'groupEventSubscribed',
        subBuilder: GroupEventSubscribed.$_createMessage)
    ..aOM<GroupEventUnsubscribe>(
        65, _omitFieldNames ? '' : 'groupEventUnsubscribe',
        subBuilder: GroupEventUnsubscribe.$_createMessage)
    ..aOM<GroupEventAvailable>(66, _omitFieldNames ? '' : 'groupEventAvailable',
        subBuilder: GroupEventAvailable.$_createMessage)
    ..aOM<UserAddPermissionSet>(
        75, _omitFieldNames ? '' : 'userAddPermissionSet',
        subBuilder: UserAddPermissionSet.$_createMessage)
    ..aOM<ReadReceiptPreferencesSet>(
        77, _omitFieldNames ? '' : 'readReceiptPreferencesSet',
        subBuilder: ReadReceiptPreferencesSet.$_createMessage)
    ..aOM<ListReadReceiptReaders>(
        78, _omitFieldNames ? '' : 'listReadReceiptReaders',
        subBuilder: ListReadReceiptReaders.$_createMessage)
    ..aOM<ReadReceiptReadersPage>(
        79, _omitFieldNames ? '' : 'readReceiptReadersPage',
        subBuilder: ReadReceiptReadersPage.$_createMessage)
    ..aOM<LiveActivityPreferencesSet>(
        81, _omitFieldNames ? '' : 'liveActivityPreferencesSet',
        subBuilder: LiveActivityPreferencesSet.$_createMessage)
    ..aOM<SubscribePresence>(82, _omitFieldNames ? '' : 'subscribePresence',
        subBuilder: SubscribePresence.$_createMessage)
    ..aOM<PresenceSubscribed>(83, _omitFieldNames ? '' : 'presenceSubscribed',
        subBuilder: PresenceSubscribed.$_createMessage)
    ..aOM<UnsubscribePresence>(84, _omitFieldNames ? '' : 'unsubscribePresence',
        subBuilder: UnsubscribePresence.$_createMessage)
    ..aOM<SubscribeTyping>(85, _omitFieldNames ? '' : 'subscribeTyping',
        subBuilder: SubscribeTyping.$_createMessage)
    ..aOM<UnsubscribeTyping>(86, _omitFieldNames ? '' : 'unsubscribeTyping',
        subBuilder: UnsubscribeTyping.$_createMessage)
    ..aOM<SetTypingState>(87, _omitFieldNames ? '' : 'setTypingState',
        subBuilder: SetTypingState.$_createMessage)
    ..aOM<TypingStateChanged>(88, _omitFieldNames ? '' : 'typingStateChanged',
        subBuilder: TypingStateChanged.$_createMessage)
    ..aOM<PresenceChanged>(89, _omitFieldNames ? '' : 'presenceChanged',
        subBuilder: PresenceChanged.$_createMessage)
    ..aOM<Error>(90, _omitFieldNames ? '' : 'error',
        subBuilder: Error.$_createMessage)
    ..aOM<GetLiveActivityPreferences>(
        91, _omitFieldNames ? '' : 'getLiveActivityPreferences',
        subBuilder: GetLiveActivityPreferences.$_createMessage)
    ..aOM<LiveActivityPreferences>(
        92, _omitFieldNames ? '' : 'liveActivityPreferences',
        subBuilder: LiveActivityPreferences.$_createMessage)
    ..aOM<SetConversationState>(
        93, _omitFieldNames ? '' : 'setConversationState',
        subBuilder: SetConversationState.$_createMessage)
    ..aOM<ConversationStateSet>(
        94, _omitFieldNames ? '' : 'conversationStateSet',
        subBuilder: ConversationStateSet.$_createMessage)
    ..aOM<PinnedMessageChanged>(
        98, _omitFieldNames ? '' : 'pinnedMessageChanged',
        subBuilder: PinnedMessageChanged.$_createMessage)
    ..aOM<GroupAnnouncementChanged>(
        100, _omitFieldNames ? '' : 'groupAnnouncementChanged',
        subBuilder: GroupAnnouncementChanged.$_createMessage)
    ..aOM<GroupRolePermissionsChanged>(
        102, _omitFieldNames ? '' : 'groupRolePermissionsChanged',
        subBuilder: GroupRolePermissionsChanged.$_createMessage)
    ..aOM<GroupMemberRoleChanged>(
        104, _omitFieldNames ? '' : 'groupMemberRoleChanged',
        subBuilder: GroupMemberRoleChanged.$_createMessage)
    ..aOM<GetGroupRolePolicyBaseline>(
        107, _omitFieldNames ? '' : 'getGroupRolePolicyBaseline',
        subBuilder: GetGroupRolePolicyBaseline.$_createMessage)
    ..aOM<GroupRolePolicyBaseline>(
        108, _omitFieldNames ? '' : 'groupRolePolicyBaseline',
        subBuilder: GroupRolePolicyBaseline.$_createMessage)
    ..aOM<UserRoomDirectoryList>(
        111, _omitFieldNames ? '' : 'userRoomDirectoryList',
        subBuilder: UserRoomDirectoryList.$_createMessage)
    ..aOM<UserRoomDirectoryPage>(
        112, _omitFieldNames ? '' : 'userRoomDirectoryPage',
        subBuilder: UserRoomDirectoryPage.$_createMessage)
    ..aOM<RoomSyncStateBatch>(113, _omitFieldNames ? '' : 'roomSyncStateBatch',
        subBuilder: RoomSyncStateBatch.$_createMessage)
    ..aOM<RoomSyncStateBatchResult>(
        114, _omitFieldNames ? '' : 'roomSyncStateBatchResult',
        subBuilder: RoomSyncStateBatchResult.$_createMessage)
    ..aOM<AccountRoomChangesStart>(
        115, _omitFieldNames ? '' : 'accountRoomChangesStart',
        subBuilder: AccountRoomChangesStart.$_createMessage)
    ..aOM<AccountRoomChangesReady>(
        116, _omitFieldNames ? '' : 'accountRoomChangesReady',
        subBuilder: AccountRoomChangesReady.$_createMessage)
    ..aOM<AccountRoomResyncRequired>(
        118, _omitFieldNames ? '' : 'accountRoomResyncRequired',
        subBuilder: AccountRoomResyncRequired.$_createMessage)
    ..aOM<RoomLatestVisibleBatch>(
        119, _omitFieldNames ? '' : 'roomLatestVisibleBatch',
        subBuilder: RoomLatestVisibleBatch.$_createMessage)
    ..aOM<RoomLatestVisibleBatchResult>(
        120, _omitFieldNames ? '' : 'roomLatestVisibleBatchResult',
        subBuilder: RoomLatestVisibleBatchResult.$_createMessage)
    ..aOM<AuthorPresentationDelta>(
        121, _omitFieldNames ? '' : 'authorPresentationDelta',
        subBuilder: AuthorPresentationDelta.$_createMessage)
    ..aOM<AuthorPresentationEnd>(
        122, _omitFieldNames ? '' : 'authorPresentationEnd',
        subBuilder: AuthorPresentationEnd.$_createMessage)
    ..aOM<AuthorPresentationEnded>(
        123, _omitFieldNames ? '' : 'authorPresentationEnded',
        subBuilder: AuthorPresentationEnded.$_createMessage)
    ..aOM<PersonalPreferenceReceipt>(
        124, _omitFieldNames ? '' : 'personalPreferenceReceipt',
        subBuilder: PersonalPreferenceReceipt.$_createMessage)
    ..aOM<PresencePublicationControl>(
        125, _omitFieldNames ? '' : 'presencePublicationControl',
        subBuilder: PresencePublicationControl.$_createMessage)
    ..aOM<PresencePublicationControlled>(
        126, _omitFieldNames ? '' : 'presencePublicationControlled',
        subBuilder: PresencePublicationControlled.$_createMessage)
    ..aOM<MessageSendOperation>(
        127, _omitFieldNames ? '' : 'messageSendOperation',
        subBuilder: MessageSendOperation.$_createMessage)
    ..aOM<MessageSendOperationRecover>(
        128, _omitFieldNames ? '' : 'messageSendOperationRecover',
        subBuilder: MessageSendOperationRecover.$_createMessage)
    ..aOM<MessageSendOperationResult>(
        129, _omitFieldNames ? '' : 'messageSendOperationResult',
        subBuilder: MessageSendOperationResult.$_createMessage)
    ..aOM<RealtimeCoverage>(130, _omitFieldNames ? '' : 'realtimeCoverage',
        subBuilder: RealtimeCoverage.$_createMessage)
    ..aOM<DeviceRoomProgressReport>(
        131, _omitFieldNames ? '' : 'deviceRoomProgressReport',
        subBuilder: DeviceRoomProgressReport.$_createMessage)
    ..aOM<DeviceRoomProgressRecorded>(
        132, _omitFieldNames ? '' : 'deviceRoomProgressRecorded',
        subBuilder: DeviceRoomProgressRecorded.$_createMessage)
    ..aOM<AuthorPresentationReceipt>(
        133, _omitFieldNames ? '' : 'authorPresentationReceipt',
        subBuilder: AuthorPresentationReceipt.$_createMessage)
    ..aOM<AuthorPresentationReceipt>(
        134, _omitFieldNames ? '' : 'authorPresentationReceipted',
        subBuilder: AuthorPresentationReceipt.$_createMessage)
    ..aOM<AuthorPresentationInterests>(
        135, _omitFieldNames ? '' : 'authorPresentationInterests',
        subBuilder: AuthorPresentationInterests.$_createMessage)
    ..aOM<AuthorPresentationInterests>(
        136, _omitFieldNames ? '' : 'authorPresentationInterestsReceived',
        subBuilder: AuthorPresentationInterests.$_createMessage)
    ..aOM<AuthorPresentationStart>(
        137, _omitFieldNames ? '' : 'authorPresentationStart',
        subBuilder: AuthorPresentationStart.$_createMessage)
    ..aOM<AuthorPresentationStart>(
        138, _omitFieldNames ? '' : 'authorPresentationStarted',
        subBuilder: AuthorPresentationStart.$_createMessage)
    ..aOM<GroupEventPullBatch>(
        139, _omitFieldNames ? '' : 'groupEventPullBatch',
        subBuilder: GroupEventPullBatch.$_createMessage)
    ..aOM<GroupEventPageBatch>(
        140, _omitFieldNames ? '' : 'groupEventPageBatch',
        subBuilder: GroupEventPageBatch.$_createMessage)
    ..aOM<GroupEventTailPull>(141, _omitFieldNames ? '' : 'groupEventTailPull',
        subBuilder: GroupEventTailPull.$_createMessage)
    ..aOM<GroupEventTailPage>(142, _omitFieldNames ? '' : 'groupEventTailPage',
        subBuilder: GroupEventTailPage.$_createMessage)
    ..aOM<CallCreate>(150, _omitFieldNames ? '' : 'callCreate',
        subBuilder: CallCreate.$_createMessage)
    ..aOM<CallCreated>(151, _omitFieldNames ? '' : 'callCreated',
        subBuilder: CallCreated.$_createMessage)
    ..aOM<CallIncoming>(152, _omitFieldNames ? '' : 'callIncoming',
        subBuilder: CallIncoming.$_createMessage)
    ..aOM<CallAccept>(153, _omitFieldNames ? '' : 'callAccept',
        subBuilder: CallAccept.$_createMessage)
    ..aOM<CallAccepted>(154, _omitFieldNames ? '' : 'callAccepted',
        subBuilder: CallAccepted.$_createMessage)
    ..aOM<CallReject>(155, _omitFieldNames ? '' : 'callReject',
        subBuilder: CallReject.$_createMessage)
    ..aOM<CallCancel>(156, _omitFieldNames ? '' : 'callCancel',
        subBuilder: CallCancel.$_createMessage)
    ..aOM<CallHangup>(157, _omitFieldNames ? '' : 'callHangup',
        subBuilder: CallHangup.$_createMessage)
    ..aOM<CallEnded>(158, _omitFieldNames ? '' : 'callEnded',
        subBuilder: CallEnded.$_createMessage)
    ..aOM<CallDismissed>(159, _omitFieldNames ? '' : 'callDismissed',
        subBuilder: CallDismissed.$_createMessage)
    ..aOM<CallMediaUpgradeRequest>(
        160, _omitFieldNames ? '' : 'callMediaUpgradeRequest',
        subBuilder: CallMediaUpgradeRequest.$_createMessage)
    ..aOM<CallMediaUpgradeRequested>(
        161, _omitFieldNames ? '' : 'callMediaUpgradeRequested',
        subBuilder: CallMediaUpgradeRequested.$_createMessage)
    ..aOM<CallMediaUpgradeRespond>(
        162, _omitFieldNames ? '' : 'callMediaUpgradeRespond',
        subBuilder: CallMediaUpgradeRespond.$_createMessage)
    ..aOM<CallMediaUpgradeResponded>(
        163, _omitFieldNames ? '' : 'callMediaUpgradeResponded',
        subBuilder: CallMediaUpgradeResponded.$_createMessage)
    ..aOM<CallMediaDowngrade>(164, _omitFieldNames ? '' : 'callMediaDowngrade',
        subBuilder: CallMediaDowngrade.$_createMessage)
    ..aOM<CallMediaDowngraded>(
        165, _omitFieldNames ? '' : 'callMediaDowngraded',
        subBuilder: CallMediaDowngraded.$_createMessage)
    ..aOM<CallRenewMediaGrant>(
        166, _omitFieldNames ? '' : 'callRenewMediaGrant',
        subBuilder: CallRenewMediaGrant.$_createMessage)
    ..aOM<CallMediaGrantRenewed>(
        167, _omitFieldNames ? '' : 'callMediaGrantRenewed',
        subBuilder: CallMediaGrantRenewed.$_createMessage)
    ..aOM<CallSyncActive>(168, _omitFieldNames ? '' : 'callSyncActive',
        subBuilder: CallSyncActive.$_createMessage)
    ..aOM<CallActiveState>(169, _omitFieldNames ? '' : 'callActiveState',
        subBuilder: CallActiveState.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Envelope clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Envelope copyWith(void Function(Envelope) updates) =>
      super.copyWith((message) => updates(message as Envelope)) as Envelope;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Envelope() / Envelope.new instead')
  static Envelope create() => Envelope._();
  static $pb.GeneratedMessage $_createMessage() => Envelope._();
  @$core.override
  Envelope createEmptyInstance() => Envelope._();
  @$core.pragma('dart2js:noInline')
  static Envelope getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Envelope>(Envelope.$_createMessage);
  static Envelope? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(21)
  @$pb.TagNumber(23)
  @$pb.TagNumber(25)
  @$pb.TagNumber(29)
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  @$pb.TagNumber(33)
  @$pb.TagNumber(34)
  @$pb.TagNumber(35)
  @$pb.TagNumber(36)
  @$pb.TagNumber(37)
  @$pb.TagNumber(38)
  @$pb.TagNumber(39)
  @$pb.TagNumber(40)
  @$pb.TagNumber(41)
  @$pb.TagNumber(42)
  @$pb.TagNumber(46)
  @$pb.TagNumber(48)
  @$pb.TagNumber(50)
  @$pb.TagNumber(54)
  @$pb.TagNumber(56)
  @$pb.TagNumber(59)
  @$pb.TagNumber(60)
  @$pb.TagNumber(61)
  @$pb.TagNumber(62)
  @$pb.TagNumber(63)
  @$pb.TagNumber(64)
  @$pb.TagNumber(65)
  @$pb.TagNumber(66)
  @$pb.TagNumber(75)
  @$pb.TagNumber(77)
  @$pb.TagNumber(78)
  @$pb.TagNumber(79)
  @$pb.TagNumber(81)
  @$pb.TagNumber(82)
  @$pb.TagNumber(83)
  @$pb.TagNumber(84)
  @$pb.TagNumber(85)
  @$pb.TagNumber(86)
  @$pb.TagNumber(87)
  @$pb.TagNumber(88)
  @$pb.TagNumber(89)
  @$pb.TagNumber(90)
  @$pb.TagNumber(91)
  @$pb.TagNumber(92)
  @$pb.TagNumber(93)
  @$pb.TagNumber(94)
  @$pb.TagNumber(98)
  @$pb.TagNumber(100)
  @$pb.TagNumber(102)
  @$pb.TagNumber(104)
  @$pb.TagNumber(107)
  @$pb.TagNumber(108)
  @$pb.TagNumber(111)
  @$pb.TagNumber(112)
  @$pb.TagNumber(113)
  @$pb.TagNumber(114)
  @$pb.TagNumber(115)
  @$pb.TagNumber(116)
  @$pb.TagNumber(118)
  @$pb.TagNumber(119)
  @$pb.TagNumber(120)
  @$pb.TagNumber(121)
  @$pb.TagNumber(122)
  @$pb.TagNumber(123)
  @$pb.TagNumber(124)
  @$pb.TagNumber(125)
  @$pb.TagNumber(126)
  @$pb.TagNumber(127)
  @$pb.TagNumber(128)
  @$pb.TagNumber(129)
  @$pb.TagNumber(130)
  @$pb.TagNumber(131)
  @$pb.TagNumber(132)
  @$pb.TagNumber(133)
  @$pb.TagNumber(134)
  @$pb.TagNumber(135)
  @$pb.TagNumber(136)
  @$pb.TagNumber(137)
  @$pb.TagNumber(138)
  @$pb.TagNumber(139)
  @$pb.TagNumber(140)
  @$pb.TagNumber(141)
  @$pb.TagNumber(142)
  @$pb.TagNumber(150)
  @$pb.TagNumber(151)
  @$pb.TagNumber(152)
  @$pb.TagNumber(153)
  @$pb.TagNumber(154)
  @$pb.TagNumber(155)
  @$pb.TagNumber(156)
  @$pb.TagNumber(157)
  @$pb.TagNumber(158)
  @$pb.TagNumber(159)
  @$pb.TagNumber(160)
  @$pb.TagNumber(161)
  @$pb.TagNumber(162)
  @$pb.TagNumber(163)
  @$pb.TagNumber(164)
  @$pb.TagNumber(165)
  @$pb.TagNumber(166)
  @$pb.TagNumber(167)
  @$pb.TagNumber(168)
  @$pb.TagNumber(169)
  Envelope_Body whichBody() => _Envelope_BodyByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(21)
  @$pb.TagNumber(23)
  @$pb.TagNumber(25)
  @$pb.TagNumber(29)
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  @$pb.TagNumber(33)
  @$pb.TagNumber(34)
  @$pb.TagNumber(35)
  @$pb.TagNumber(36)
  @$pb.TagNumber(37)
  @$pb.TagNumber(38)
  @$pb.TagNumber(39)
  @$pb.TagNumber(40)
  @$pb.TagNumber(41)
  @$pb.TagNumber(42)
  @$pb.TagNumber(46)
  @$pb.TagNumber(48)
  @$pb.TagNumber(50)
  @$pb.TagNumber(54)
  @$pb.TagNumber(56)
  @$pb.TagNumber(59)
  @$pb.TagNumber(60)
  @$pb.TagNumber(61)
  @$pb.TagNumber(62)
  @$pb.TagNumber(63)
  @$pb.TagNumber(64)
  @$pb.TagNumber(65)
  @$pb.TagNumber(66)
  @$pb.TagNumber(75)
  @$pb.TagNumber(77)
  @$pb.TagNumber(78)
  @$pb.TagNumber(79)
  @$pb.TagNumber(81)
  @$pb.TagNumber(82)
  @$pb.TagNumber(83)
  @$pb.TagNumber(84)
  @$pb.TagNumber(85)
  @$pb.TagNumber(86)
  @$pb.TagNumber(87)
  @$pb.TagNumber(88)
  @$pb.TagNumber(89)
  @$pb.TagNumber(90)
  @$pb.TagNumber(91)
  @$pb.TagNumber(92)
  @$pb.TagNumber(93)
  @$pb.TagNumber(94)
  @$pb.TagNumber(98)
  @$pb.TagNumber(100)
  @$pb.TagNumber(102)
  @$pb.TagNumber(104)
  @$pb.TagNumber(107)
  @$pb.TagNumber(108)
  @$pb.TagNumber(111)
  @$pb.TagNumber(112)
  @$pb.TagNumber(113)
  @$pb.TagNumber(114)
  @$pb.TagNumber(115)
  @$pb.TagNumber(116)
  @$pb.TagNumber(118)
  @$pb.TagNumber(119)
  @$pb.TagNumber(120)
  @$pb.TagNumber(121)
  @$pb.TagNumber(122)
  @$pb.TagNumber(123)
  @$pb.TagNumber(124)
  @$pb.TagNumber(125)
  @$pb.TagNumber(126)
  @$pb.TagNumber(127)
  @$pb.TagNumber(128)
  @$pb.TagNumber(129)
  @$pb.TagNumber(130)
  @$pb.TagNumber(131)
  @$pb.TagNumber(132)
  @$pb.TagNumber(133)
  @$pb.TagNumber(134)
  @$pb.TagNumber(135)
  @$pb.TagNumber(136)
  @$pb.TagNumber(137)
  @$pb.TagNumber(138)
  @$pb.TagNumber(139)
  @$pb.TagNumber(140)
  @$pb.TagNumber(141)
  @$pb.TagNumber(142)
  @$pb.TagNumber(150)
  @$pb.TagNumber(151)
  @$pb.TagNumber(152)
  @$pb.TagNumber(153)
  @$pb.TagNumber(154)
  @$pb.TagNumber(155)
  @$pb.TagNumber(156)
  @$pb.TagNumber(157)
  @$pb.TagNumber(158)
  @$pb.TagNumber(159)
  @$pb.TagNumber(160)
  @$pb.TagNumber(161)
  @$pb.TagNumber(162)
  @$pb.TagNumber(163)
  @$pb.TagNumber(164)
  @$pb.TagNumber(165)
  @$pb.TagNumber(166)
  @$pb.TagNumber(167)
  @$pb.TagNumber(168)
  @$pb.TagNumber(169)
  void clearBody() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $fixnum.Int64 get requestId => $_getI64(0);
  @$pb.TagNumber(1)
  set requestId($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRequestId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRequestId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get protocolVersion => $_getIZ(1);
  @$pb.TagNumber(2)
  set protocolVersion($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasProtocolVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearProtocolVersion() => $_clearField(2);

  @$pb.TagNumber(10)
  ClientHello get clientHello => $_getN(2);
  @$pb.TagNumber(10)
  set clientHello(ClientHello value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasClientHello() => $_has(2);
  @$pb.TagNumber(10)
  void clearClientHello() => $_clearField(10);
  @$pb.TagNumber(10)
  ClientHello ensureClientHello() => $_ensure(2);

  @$pb.TagNumber(11)
  ServerHello get serverHello => $_getN(3);
  @$pb.TagNumber(11)
  set serverHello(ServerHello value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasServerHello() => $_has(3);
  @$pb.TagNumber(11)
  void clearServerHello() => $_clearField(11);
  @$pb.TagNumber(11)
  ServerHello ensureServerHello() => $_ensure(3);

  @$pb.TagNumber(12)
  Authenticate get authenticate => $_getN(4);
  @$pb.TagNumber(12)
  set authenticate(Authenticate value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasAuthenticate() => $_has(4);
  @$pb.TagNumber(12)
  void clearAuthenticate() => $_clearField(12);
  @$pb.TagNumber(12)
  Authenticate ensureAuthenticate() => $_ensure(4);

  @$pb.TagNumber(13)
  Authenticated get authenticated => $_getN(5);
  @$pb.TagNumber(13)
  set authenticated(Authenticated value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasAuthenticated() => $_has(5);
  @$pb.TagNumber(13)
  void clearAuthenticated() => $_clearField(13);
  @$pb.TagNumber(13)
  Authenticated ensureAuthenticated() => $_ensure(5);

  @$pb.TagNumber(14)
  Heartbeat get heartbeat => $_getN(6);
  @$pb.TagNumber(14)
  set heartbeat(Heartbeat value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasHeartbeat() => $_has(6);
  @$pb.TagNumber(14)
  void clearHeartbeat() => $_clearField(14);
  @$pb.TagNumber(14)
  Heartbeat ensureHeartbeat() => $_ensure(6);

  @$pb.TagNumber(15)
  HeartbeatAck get heartbeatAck => $_getN(7);
  @$pb.TagNumber(15)
  set heartbeatAck(HeartbeatAck value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasHeartbeatAck() => $_has(7);
  @$pb.TagNumber(15)
  void clearHeartbeatAck() => $_clearField(15);
  @$pb.TagNumber(15)
  HeartbeatAck ensureHeartbeatAck() => $_ensure(7);

  @$pb.TagNumber(21)
  MessageAccepted get messageAccepted => $_getN(8);
  @$pb.TagNumber(21)
  set messageAccepted(MessageAccepted value) => $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasMessageAccepted() => $_has(8);
  @$pb.TagNumber(21)
  void clearMessageAccepted() => $_clearField(21);
  @$pb.TagNumber(21)
  MessageAccepted ensureMessageAccepted() => $_ensure(8);

  @$pb.TagNumber(23)
  MembershipChanged get membershipChanged => $_getN(9);
  @$pb.TagNumber(23)
  set membershipChanged(MembershipChanged value) => $_setField(23, value);
  @$pb.TagNumber(23)
  $core.bool hasMembershipChanged() => $_has(9);
  @$pb.TagNumber(23)
  void clearMembershipChanged() => $_clearField(23);
  @$pb.TagNumber(23)
  MembershipChanged ensureMembershipChanged() => $_ensure(9);

  @$pb.TagNumber(25)
  MessageWithdrawn get messageWithdrawn => $_getN(10);
  @$pb.TagNumber(25)
  set messageWithdrawn(MessageWithdrawn value) => $_setField(25, value);
  @$pb.TagNumber(25)
  $core.bool hasMessageWithdrawn() => $_has(10);
  @$pb.TagNumber(25)
  void clearMessageWithdrawn() => $_clearField(25);
  @$pb.TagNumber(25)
  MessageWithdrawn ensureMessageWithdrawn() => $_ensure(10);

  @$pb.TagNumber(29)
  MessageEdited get messageEdited => $_getN(11);
  @$pb.TagNumber(29)
  set messageEdited(MessageEdited value) => $_setField(29, value);
  @$pb.TagNumber(29)
  $core.bool hasMessageEdited() => $_has(11);
  @$pb.TagNumber(29)
  void clearMessageEdited() => $_clearField(29);
  @$pb.TagNumber(29)
  MessageEdited ensureMessageEdited() => $_ensure(11);

  @$pb.TagNumber(30)
  SyncPull get syncPull => $_getN(12);
  @$pb.TagNumber(30)
  set syncPull(SyncPull value) => $_setField(30, value);
  @$pb.TagNumber(30)
  $core.bool hasSyncPull() => $_has(12);
  @$pb.TagNumber(30)
  void clearSyncPull() => $_clearField(30);
  @$pb.TagNumber(30)
  SyncPull ensureSyncPull() => $_ensure(12);

  @$pb.TagNumber(31)
  SyncBatch get syncBatch => $_getN(13);
  @$pb.TagNumber(31)
  set syncBatch(SyncBatch value) => $_setField(31, value);
  @$pb.TagNumber(31)
  $core.bool hasSyncBatch() => $_has(13);
  @$pb.TagNumber(31)
  void clearSyncBatch() => $_clearField(31);
  @$pb.TagNumber(31)
  SyncBatch ensureSyncBatch() => $_ensure(13);

  @$pb.TagNumber(32)
  SyncAck get syncAck => $_getN(14);
  @$pb.TagNumber(32)
  set syncAck(SyncAck value) => $_setField(32, value);
  @$pb.TagNumber(32)
  $core.bool hasSyncAck() => $_has(14);
  @$pb.TagNumber(32)
  void clearSyncAck() => $_clearField(32);
  @$pb.TagNumber(32)
  SyncAck ensureSyncAck() => $_ensure(14);

  @$pb.TagNumber(33)
  ResetRequired get resetRequired => $_getN(15);
  @$pb.TagNumber(33)
  set resetRequired(ResetRequired value) => $_setField(33, value);
  @$pb.TagNumber(33)
  $core.bool hasResetRequired() => $_has(15);
  @$pb.TagNumber(33)
  void clearResetRequired() => $_clearField(33);
  @$pb.TagNumber(33)
  ResetRequired ensureResetRequired() => $_ensure(15);

  @$pb.TagNumber(34)
  SnapshotAck get snapshotAck => $_getN(16);
  @$pb.TagNumber(34)
  set snapshotAck(SnapshotAck value) => $_setField(34, value);
  @$pb.TagNumber(34)
  $core.bool hasSnapshotAck() => $_has(16);
  @$pb.TagNumber(34)
  void clearSnapshotAck() => $_clearField(34);
  @$pb.TagNumber(34)
  SnapshotAck ensureSnapshotAck() => $_ensure(16);

  @$pb.TagNumber(35)
  Acknowledged get acknowledged => $_getN(17);
  @$pb.TagNumber(35)
  set acknowledged(Acknowledged value) => $_setField(35, value);
  @$pb.TagNumber(35)
  $core.bool hasAcknowledged() => $_has(17);
  @$pb.TagNumber(35)
  void clearAcknowledged() => $_clearField(35);
  @$pb.TagNumber(35)
  Acknowledged ensureAcknowledged() => $_ensure(17);

  @$pb.TagNumber(36)
  SyncSnapshot get syncSnapshot => $_getN(18);
  @$pb.TagNumber(36)
  set syncSnapshot(SyncSnapshot value) => $_setField(36, value);
  @$pb.TagNumber(36)
  $core.bool hasSyncSnapshot() => $_has(18);
  @$pb.TagNumber(36)
  void clearSyncSnapshot() => $_clearField(36);
  @$pb.TagNumber(36)
  SyncSnapshot ensureSyncSnapshot() => $_ensure(18);

  @$pb.TagNumber(37)
  SnapshotManifest get snapshotManifest => $_getN(19);
  @$pb.TagNumber(37)
  set snapshotManifest(SnapshotManifest value) => $_setField(37, value);
  @$pb.TagNumber(37)
  $core.bool hasSnapshotManifest() => $_has(19);
  @$pb.TagNumber(37)
  void clearSnapshotManifest() => $_clearField(37);
  @$pb.TagNumber(37)
  SnapshotManifest ensureSnapshotManifest() => $_ensure(19);

  @$pb.TagNumber(38)
  SnapshotPagePull get snapshotPagePull => $_getN(20);
  @$pb.TagNumber(38)
  set snapshotPagePull(SnapshotPagePull value) => $_setField(38, value);
  @$pb.TagNumber(38)
  $core.bool hasSnapshotPagePull() => $_has(20);
  @$pb.TagNumber(38)
  void clearSnapshotPagePull() => $_clearField(38);
  @$pb.TagNumber(38)
  SnapshotPagePull ensureSnapshotPagePull() => $_ensure(20);

  @$pb.TagNumber(39)
  SnapshotPage get snapshotPage => $_getN(21);
  @$pb.TagNumber(39)
  set snapshotPage(SnapshotPage value) => $_setField(39, value);
  @$pb.TagNumber(39)
  $core.bool hasSnapshotPage() => $_has(21);
  @$pb.TagNumber(39)
  void clearSnapshotPage() => $_clearField(39);
  @$pb.TagNumber(39)
  SnapshotPage ensureSnapshotPage() => $_ensure(21);

  @$pb.TagNumber(40)
  SyncAvailable get syncAvailable => $_getN(22);
  @$pb.TagNumber(40)
  set syncAvailable(SyncAvailable value) => $_setField(40, value);
  @$pb.TagNumber(40)
  $core.bool hasSyncAvailable() => $_has(22);
  @$pb.TagNumber(40)
  void clearSyncAvailable() => $_clearField(40);
  @$pb.TagNumber(40)
  SyncAvailable ensureSyncAvailable() => $_ensure(22);

  @$pb.TagNumber(41)
  RecordReadReceipt get recordReadReceipt => $_getN(23);
  @$pb.TagNumber(41)
  set recordReadReceipt(RecordReadReceipt value) => $_setField(41, value);
  @$pb.TagNumber(41)
  $core.bool hasRecordReadReceipt() => $_has(23);
  @$pb.TagNumber(41)
  void clearRecordReadReceipt() => $_clearField(41);
  @$pb.TagNumber(41)
  RecordReadReceipt ensureRecordReadReceipt() => $_ensure(23);

  @$pb.TagNumber(42)
  ReadReceiptRecorded get readReceiptRecorded => $_getN(24);
  @$pb.TagNumber(42)
  set readReceiptRecorded(ReadReceiptRecorded value) => $_setField(42, value);
  @$pb.TagNumber(42)
  $core.bool hasReadReceiptRecorded() => $_has(24);
  @$pb.TagNumber(42)
  void clearReadReceiptRecorded() => $_clearField(42);
  @$pb.TagNumber(42)
  ReadReceiptRecorded ensureReadReceiptRecorded() => $_ensure(24);

  @$pb.TagNumber(46)
  StrangerMessagePermissionSet get strangerMessagePermissionSet => $_getN(25);
  @$pb.TagNumber(46)
  set strangerMessagePermissionSet(StrangerMessagePermissionSet value) =>
      $_setField(46, value);
  @$pb.TagNumber(46)
  $core.bool hasStrangerMessagePermissionSet() => $_has(25);
  @$pb.TagNumber(46)
  void clearStrangerMessagePermissionSet() => $_clearField(46);
  @$pb.TagNumber(46)
  StrangerMessagePermissionSet ensureStrangerMessagePermissionSet() =>
      $_ensure(25);

  @$pb.TagNumber(48)
  RelationshipChanged get relationshipChanged => $_getN(26);
  @$pb.TagNumber(48)
  set relationshipChanged(RelationshipChanged value) => $_setField(48, value);
  @$pb.TagNumber(48)
  $core.bool hasRelationshipChanged() => $_has(26);
  @$pb.TagNumber(48)
  void clearRelationshipChanged() => $_clearField(48);
  @$pb.TagNumber(48)
  RelationshipChanged ensureRelationshipChanged() => $_ensure(26);

  @$pb.TagNumber(50)
  UserBlockChanged get userBlockChanged => $_getN(27);
  @$pb.TagNumber(50)
  set userBlockChanged(UserBlockChanged value) => $_setField(50, value);
  @$pb.TagNumber(50)
  $core.bool hasUserBlockChanged() => $_has(27);
  @$pb.TagNumber(50)
  void clearUserBlockChanged() => $_clearField(50);
  @$pb.TagNumber(50)
  UserBlockChanged ensureUserBlockChanged() => $_ensure(27);

  @$pb.TagNumber(54)
  MemberMuted get memberMuted => $_getN(28);
  @$pb.TagNumber(54)
  set memberMuted(MemberMuted value) => $_setField(54, value);
  @$pb.TagNumber(54)
  $core.bool hasMemberMuted() => $_has(28);
  @$pb.TagNumber(54)
  void clearMemberMuted() => $_clearField(54);
  @$pb.TagNumber(54)
  MemberMuted ensureMemberMuted() => $_ensure(28);

  @$pb.TagNumber(56)
  MemberRemovedByModerator get memberRemovedByModerator => $_getN(29);
  @$pb.TagNumber(56)
  set memberRemovedByModerator(MemberRemovedByModerator value) =>
      $_setField(56, value);
  @$pb.TagNumber(56)
  $core.bool hasMemberRemovedByModerator() => $_has(29);
  @$pb.TagNumber(56)
  void clearMemberRemovedByModerator() => $_clearField(56);
  @$pb.TagNumber(56)
  MemberRemovedByModerator ensureMemberRemovedByModerator() => $_ensure(29);

  @$pb.TagNumber(59)
  ListRoomMembers get listRoomMembers => $_getN(30);
  @$pb.TagNumber(59)
  set listRoomMembers(ListRoomMembers value) => $_setField(59, value);
  @$pb.TagNumber(59)
  $core.bool hasListRoomMembers() => $_has(30);
  @$pb.TagNumber(59)
  void clearListRoomMembers() => $_clearField(59);
  @$pb.TagNumber(59)
  ListRoomMembers ensureListRoomMembers() => $_ensure(30);

  @$pb.TagNumber(60)
  RoomMembersPage get roomMembersPage => $_getN(31);
  @$pb.TagNumber(60)
  set roomMembersPage(RoomMembersPage value) => $_setField(60, value);
  @$pb.TagNumber(60)
  $core.bool hasRoomMembersPage() => $_has(31);
  @$pb.TagNumber(60)
  void clearRoomMembersPage() => $_clearField(60);
  @$pb.TagNumber(60)
  RoomMembersPage ensureRoomMembersPage() => $_ensure(31);

  @$pb.TagNumber(61)
  GroupEventPull get groupEventPull => $_getN(32);
  @$pb.TagNumber(61)
  set groupEventPull(GroupEventPull value) => $_setField(61, value);
  @$pb.TagNumber(61)
  $core.bool hasGroupEventPull() => $_has(32);
  @$pb.TagNumber(61)
  void clearGroupEventPull() => $_clearField(61);
  @$pb.TagNumber(61)
  GroupEventPull ensureGroupEventPull() => $_ensure(32);

  @$pb.TagNumber(62)
  GroupEventPage get groupEventPage => $_getN(33);
  @$pb.TagNumber(62)
  set groupEventPage(GroupEventPage value) => $_setField(62, value);
  @$pb.TagNumber(62)
  $core.bool hasGroupEventPage() => $_has(33);
  @$pb.TagNumber(62)
  void clearGroupEventPage() => $_clearField(62);
  @$pb.TagNumber(62)
  GroupEventPage ensureGroupEventPage() => $_ensure(33);

  @$pb.TagNumber(63)
  GroupEventSubscribe get groupEventSubscribe => $_getN(34);
  @$pb.TagNumber(63)
  set groupEventSubscribe(GroupEventSubscribe value) => $_setField(63, value);
  @$pb.TagNumber(63)
  $core.bool hasGroupEventSubscribe() => $_has(34);
  @$pb.TagNumber(63)
  void clearGroupEventSubscribe() => $_clearField(63);
  @$pb.TagNumber(63)
  GroupEventSubscribe ensureGroupEventSubscribe() => $_ensure(34);

  @$pb.TagNumber(64)
  GroupEventSubscribed get groupEventSubscribed => $_getN(35);
  @$pb.TagNumber(64)
  set groupEventSubscribed(GroupEventSubscribed value) => $_setField(64, value);
  @$pb.TagNumber(64)
  $core.bool hasGroupEventSubscribed() => $_has(35);
  @$pb.TagNumber(64)
  void clearGroupEventSubscribed() => $_clearField(64);
  @$pb.TagNumber(64)
  GroupEventSubscribed ensureGroupEventSubscribed() => $_ensure(35);

  @$pb.TagNumber(65)
  GroupEventUnsubscribe get groupEventUnsubscribe => $_getN(36);
  @$pb.TagNumber(65)
  set groupEventUnsubscribe(GroupEventUnsubscribe value) =>
      $_setField(65, value);
  @$pb.TagNumber(65)
  $core.bool hasGroupEventUnsubscribe() => $_has(36);
  @$pb.TagNumber(65)
  void clearGroupEventUnsubscribe() => $_clearField(65);
  @$pb.TagNumber(65)
  GroupEventUnsubscribe ensureGroupEventUnsubscribe() => $_ensure(36);

  /// Server initiated, request_id = 0. Non-authoritative wake with optional
  /// contiguous live room events.
  @$pb.TagNumber(66)
  GroupEventAvailable get groupEventAvailable => $_getN(37);
  @$pb.TagNumber(66)
  set groupEventAvailable(GroupEventAvailable value) => $_setField(66, value);
  @$pb.TagNumber(66)
  $core.bool hasGroupEventAvailable() => $_has(37);
  @$pb.TagNumber(66)
  void clearGroupEventAvailable() => $_clearField(66);
  @$pb.TagNumber(66)
  GroupEventAvailable ensureGroupEventAvailable() => $_ensure(37);

  @$pb.TagNumber(75)
  UserAddPermissionSet get userAddPermissionSet => $_getN(38);
  @$pb.TagNumber(75)
  set userAddPermissionSet(UserAddPermissionSet value) => $_setField(75, value);
  @$pb.TagNumber(75)
  $core.bool hasUserAddPermissionSet() => $_has(38);
  @$pb.TagNumber(75)
  void clearUserAddPermissionSet() => $_clearField(75);
  @$pb.TagNumber(75)
  UserAddPermissionSet ensureUserAddPermissionSet() => $_ensure(38);

  @$pb.TagNumber(77)
  ReadReceiptPreferencesSet get readReceiptPreferencesSet => $_getN(39);
  @$pb.TagNumber(77)
  set readReceiptPreferencesSet(ReadReceiptPreferencesSet value) =>
      $_setField(77, value);
  @$pb.TagNumber(77)
  $core.bool hasReadReceiptPreferencesSet() => $_has(39);
  @$pb.TagNumber(77)
  void clearReadReceiptPreferencesSet() => $_clearField(77);
  @$pb.TagNumber(77)
  ReadReceiptPreferencesSet ensureReadReceiptPreferencesSet() => $_ensure(39);

  @$pb.TagNumber(78)
  ListReadReceiptReaders get listReadReceiptReaders => $_getN(40);
  @$pb.TagNumber(78)
  set listReadReceiptReaders(ListReadReceiptReaders value) =>
      $_setField(78, value);
  @$pb.TagNumber(78)
  $core.bool hasListReadReceiptReaders() => $_has(40);
  @$pb.TagNumber(78)
  void clearListReadReceiptReaders() => $_clearField(78);
  @$pb.TagNumber(78)
  ListReadReceiptReaders ensureListReadReceiptReaders() => $_ensure(40);

  @$pb.TagNumber(79)
  ReadReceiptReadersPage get readReceiptReadersPage => $_getN(41);
  @$pb.TagNumber(79)
  set readReceiptReadersPage(ReadReceiptReadersPage value) =>
      $_setField(79, value);
  @$pb.TagNumber(79)
  $core.bool hasReadReceiptReadersPage() => $_has(41);
  @$pb.TagNumber(79)
  void clearReadReceiptReadersPage() => $_clearField(79);
  @$pb.TagNumber(79)
  ReadReceiptReadersPage ensureReadReceiptReadersPage() => $_ensure(41);

  @$pb.TagNumber(81)
  LiveActivityPreferencesSet get liveActivityPreferencesSet => $_getN(42);
  @$pb.TagNumber(81)
  set liveActivityPreferencesSet(LiveActivityPreferencesSet value) =>
      $_setField(81, value);
  @$pb.TagNumber(81)
  $core.bool hasLiveActivityPreferencesSet() => $_has(42);
  @$pb.TagNumber(81)
  void clearLiveActivityPreferencesSet() => $_clearField(81);
  @$pb.TagNumber(81)
  LiveActivityPreferencesSet ensureLiveActivityPreferencesSet() => $_ensure(42);

  @$pb.TagNumber(82)
  SubscribePresence get subscribePresence => $_getN(43);
  @$pb.TagNumber(82)
  set subscribePresence(SubscribePresence value) => $_setField(82, value);
  @$pb.TagNumber(82)
  $core.bool hasSubscribePresence() => $_has(43);
  @$pb.TagNumber(82)
  void clearSubscribePresence() => $_clearField(82);
  @$pb.TagNumber(82)
  SubscribePresence ensureSubscribePresence() => $_ensure(43);

  @$pb.TagNumber(83)
  PresenceSubscribed get presenceSubscribed => $_getN(44);
  @$pb.TagNumber(83)
  set presenceSubscribed(PresenceSubscribed value) => $_setField(83, value);
  @$pb.TagNumber(83)
  $core.bool hasPresenceSubscribed() => $_has(44);
  @$pb.TagNumber(83)
  void clearPresenceSubscribed() => $_clearField(83);
  @$pb.TagNumber(83)
  PresenceSubscribed ensurePresenceSubscribed() => $_ensure(44);

  @$pb.TagNumber(84)
  UnsubscribePresence get unsubscribePresence => $_getN(45);
  @$pb.TagNumber(84)
  set unsubscribePresence(UnsubscribePresence value) => $_setField(84, value);
  @$pb.TagNumber(84)
  $core.bool hasUnsubscribePresence() => $_has(45);
  @$pb.TagNumber(84)
  void clearUnsubscribePresence() => $_clearField(84);
  @$pb.TagNumber(84)
  UnsubscribePresence ensureUnsubscribePresence() => $_ensure(45);

  @$pb.TagNumber(85)
  SubscribeTyping get subscribeTyping => $_getN(46);
  @$pb.TagNumber(85)
  set subscribeTyping(SubscribeTyping value) => $_setField(85, value);
  @$pb.TagNumber(85)
  $core.bool hasSubscribeTyping() => $_has(46);
  @$pb.TagNumber(85)
  void clearSubscribeTyping() => $_clearField(85);
  @$pb.TagNumber(85)
  SubscribeTyping ensureSubscribeTyping() => $_ensure(46);

  @$pb.TagNumber(86)
  UnsubscribeTyping get unsubscribeTyping => $_getN(47);
  @$pb.TagNumber(86)
  set unsubscribeTyping(UnsubscribeTyping value) => $_setField(86, value);
  @$pb.TagNumber(86)
  $core.bool hasUnsubscribeTyping() => $_has(47);
  @$pb.TagNumber(86)
  void clearUnsubscribeTyping() => $_clearField(86);
  @$pb.TagNumber(86)
  UnsubscribeTyping ensureUnsubscribeTyping() => $_ensure(47);

  @$pb.TagNumber(87)
  SetTypingState get setTypingState => $_getN(48);
  @$pb.TagNumber(87)
  set setTypingState(SetTypingState value) => $_setField(87, value);
  @$pb.TagNumber(87)
  $core.bool hasSetTypingState() => $_has(48);
  @$pb.TagNumber(87)
  void clearSetTypingState() => $_clearField(87);
  @$pb.TagNumber(87)
  SetTypingState ensureSetTypingState() => $_ensure(48);

  @$pb.TagNumber(88)
  TypingStateChanged get typingStateChanged => $_getN(49);
  @$pb.TagNumber(88)
  set typingStateChanged(TypingStateChanged value) => $_setField(88, value);
  @$pb.TagNumber(88)
  $core.bool hasTypingStateChanged() => $_has(49);
  @$pb.TagNumber(88)
  void clearTypingStateChanged() => $_clearField(88);
  @$pb.TagNumber(88)
  TypingStateChanged ensureTypingStateChanged() => $_ensure(49);

  @$pb.TagNumber(89)
  PresenceChanged get presenceChanged => $_getN(50);
  @$pb.TagNumber(89)
  set presenceChanged(PresenceChanged value) => $_setField(89, value);
  @$pb.TagNumber(89)
  $core.bool hasPresenceChanged() => $_has(50);
  @$pb.TagNumber(89)
  void clearPresenceChanged() => $_clearField(89);
  @$pb.TagNumber(89)
  PresenceChanged ensurePresenceChanged() => $_ensure(50);

  @$pb.TagNumber(90)
  Error get error => $_getN(51);
  @$pb.TagNumber(90)
  set error(Error value) => $_setField(90, value);
  @$pb.TagNumber(90)
  $core.bool hasError() => $_has(51);
  @$pb.TagNumber(90)
  void clearError() => $_clearField(90);
  @$pb.TagNumber(90)
  Error ensureError() => $_ensure(51);

  @$pb.TagNumber(91)
  GetLiveActivityPreferences get getLiveActivityPreferences => $_getN(52);
  @$pb.TagNumber(91)
  set getLiveActivityPreferences(GetLiveActivityPreferences value) =>
      $_setField(91, value);
  @$pb.TagNumber(91)
  $core.bool hasGetLiveActivityPreferences() => $_has(52);
  @$pb.TagNumber(91)
  void clearGetLiveActivityPreferences() => $_clearField(91);
  @$pb.TagNumber(91)
  GetLiveActivityPreferences ensureGetLiveActivityPreferences() => $_ensure(52);

  @$pb.TagNumber(92)
  LiveActivityPreferences get liveActivityPreferences => $_getN(53);
  @$pb.TagNumber(92)
  set liveActivityPreferences(LiveActivityPreferences value) =>
      $_setField(92, value);
  @$pb.TagNumber(92)
  $core.bool hasLiveActivityPreferences() => $_has(53);
  @$pb.TagNumber(92)
  void clearLiveActivityPreferences() => $_clearField(92);
  @$pb.TagNumber(92)
  LiveActivityPreferences ensureLiveActivityPreferences() => $_ensure(53);

  @$pb.TagNumber(93)
  SetConversationState get setConversationState => $_getN(54);
  @$pb.TagNumber(93)
  set setConversationState(SetConversationState value) => $_setField(93, value);
  @$pb.TagNumber(93)
  $core.bool hasSetConversationState() => $_has(54);
  @$pb.TagNumber(93)
  void clearSetConversationState() => $_clearField(93);
  @$pb.TagNumber(93)
  SetConversationState ensureSetConversationState() => $_ensure(54);

  @$pb.TagNumber(94)
  ConversationStateSet get conversationStateSet => $_getN(55);
  @$pb.TagNumber(94)
  set conversationStateSet(ConversationStateSet value) => $_setField(94, value);
  @$pb.TagNumber(94)
  $core.bool hasConversationStateSet() => $_has(55);
  @$pb.TagNumber(94)
  void clearConversationStateSet() => $_clearField(94);
  @$pb.TagNumber(94)
  ConversationStateSet ensureConversationStateSet() => $_ensure(55);

  @$pb.TagNumber(98)
  PinnedMessageChanged get pinnedMessageChanged => $_getN(56);
  @$pb.TagNumber(98)
  set pinnedMessageChanged(PinnedMessageChanged value) => $_setField(98, value);
  @$pb.TagNumber(98)
  $core.bool hasPinnedMessageChanged() => $_has(56);
  @$pb.TagNumber(98)
  void clearPinnedMessageChanged() => $_clearField(98);
  @$pb.TagNumber(98)
  PinnedMessageChanged ensurePinnedMessageChanged() => $_ensure(56);

  @$pb.TagNumber(100)
  GroupAnnouncementChanged get groupAnnouncementChanged => $_getN(57);
  @$pb.TagNumber(100)
  set groupAnnouncementChanged(GroupAnnouncementChanged value) =>
      $_setField(100, value);
  @$pb.TagNumber(100)
  $core.bool hasGroupAnnouncementChanged() => $_has(57);
  @$pb.TagNumber(100)
  void clearGroupAnnouncementChanged() => $_clearField(100);
  @$pb.TagNumber(100)
  GroupAnnouncementChanged ensureGroupAnnouncementChanged() => $_ensure(57);

  @$pb.TagNumber(102)
  GroupRolePermissionsChanged get groupRolePermissionsChanged => $_getN(58);
  @$pb.TagNumber(102)
  set groupRolePermissionsChanged(GroupRolePermissionsChanged value) =>
      $_setField(102, value);
  @$pb.TagNumber(102)
  $core.bool hasGroupRolePermissionsChanged() => $_has(58);
  @$pb.TagNumber(102)
  void clearGroupRolePermissionsChanged() => $_clearField(102);
  @$pb.TagNumber(102)
  GroupRolePermissionsChanged ensureGroupRolePermissionsChanged() =>
      $_ensure(58);

  @$pb.TagNumber(104)
  GroupMemberRoleChanged get groupMemberRoleChanged => $_getN(59);
  @$pb.TagNumber(104)
  set groupMemberRoleChanged(GroupMemberRoleChanged value) =>
      $_setField(104, value);
  @$pb.TagNumber(104)
  $core.bool hasGroupMemberRoleChanged() => $_has(59);
  @$pb.TagNumber(104)
  void clearGroupMemberRoleChanged() => $_clearField(104);
  @$pb.TagNumber(104)
  GroupMemberRoleChanged ensureGroupMemberRoleChanged() => $_ensure(59);

  @$pb.TagNumber(107)
  GetGroupRolePolicyBaseline get getGroupRolePolicyBaseline => $_getN(60);
  @$pb.TagNumber(107)
  set getGroupRolePolicyBaseline(GetGroupRolePolicyBaseline value) =>
      $_setField(107, value);
  @$pb.TagNumber(107)
  $core.bool hasGetGroupRolePolicyBaseline() => $_has(60);
  @$pb.TagNumber(107)
  void clearGetGroupRolePolicyBaseline() => $_clearField(107);
  @$pb.TagNumber(107)
  GetGroupRolePolicyBaseline ensureGetGroupRolePolicyBaseline() => $_ensure(60);

  @$pb.TagNumber(108)
  GroupRolePolicyBaseline get groupRolePolicyBaseline => $_getN(61);
  @$pb.TagNumber(108)
  set groupRolePolicyBaseline(GroupRolePolicyBaseline value) =>
      $_setField(108, value);
  @$pb.TagNumber(108)
  $core.bool hasGroupRolePolicyBaseline() => $_has(61);
  @$pb.TagNumber(108)
  void clearGroupRolePolicyBaseline() => $_clearField(108);
  @$pb.TagNumber(108)
  GroupRolePolicyBaseline ensureGroupRolePolicyBaseline() => $_ensure(61);

  @$pb.TagNumber(111)
  UserRoomDirectoryList get userRoomDirectoryList => $_getN(62);
  @$pb.TagNumber(111)
  set userRoomDirectoryList(UserRoomDirectoryList value) =>
      $_setField(111, value);
  @$pb.TagNumber(111)
  $core.bool hasUserRoomDirectoryList() => $_has(62);
  @$pb.TagNumber(111)
  void clearUserRoomDirectoryList() => $_clearField(111);
  @$pb.TagNumber(111)
  UserRoomDirectoryList ensureUserRoomDirectoryList() => $_ensure(62);

  @$pb.TagNumber(112)
  UserRoomDirectoryPage get userRoomDirectoryPage => $_getN(63);
  @$pb.TagNumber(112)
  set userRoomDirectoryPage(UserRoomDirectoryPage value) =>
      $_setField(112, value);
  @$pb.TagNumber(112)
  $core.bool hasUserRoomDirectoryPage() => $_has(63);
  @$pb.TagNumber(112)
  void clearUserRoomDirectoryPage() => $_clearField(112);
  @$pb.TagNumber(112)
  UserRoomDirectoryPage ensureUserRoomDirectoryPage() => $_ensure(63);

  @$pb.TagNumber(113)
  RoomSyncStateBatch get roomSyncStateBatch => $_getN(64);
  @$pb.TagNumber(113)
  set roomSyncStateBatch(RoomSyncStateBatch value) => $_setField(113, value);
  @$pb.TagNumber(113)
  $core.bool hasRoomSyncStateBatch() => $_has(64);
  @$pb.TagNumber(113)
  void clearRoomSyncStateBatch() => $_clearField(113);
  @$pb.TagNumber(113)
  RoomSyncStateBatch ensureRoomSyncStateBatch() => $_ensure(64);

  @$pb.TagNumber(114)
  RoomSyncStateBatchResult get roomSyncStateBatchResult => $_getN(65);
  @$pb.TagNumber(114)
  set roomSyncStateBatchResult(RoomSyncStateBatchResult value) =>
      $_setField(114, value);
  @$pb.TagNumber(114)
  $core.bool hasRoomSyncStateBatchResult() => $_has(65);
  @$pb.TagNumber(114)
  void clearRoomSyncStateBatchResult() => $_clearField(114);
  @$pb.TagNumber(114)
  RoomSyncStateBatchResult ensureRoomSyncStateBatchResult() => $_ensure(65);

  @$pb.TagNumber(115)
  AccountRoomChangesStart get accountRoomChangesStart => $_getN(66);
  @$pb.TagNumber(115)
  set accountRoomChangesStart(AccountRoomChangesStart value) =>
      $_setField(115, value);
  @$pb.TagNumber(115)
  $core.bool hasAccountRoomChangesStart() => $_has(66);
  @$pb.TagNumber(115)
  void clearAccountRoomChangesStart() => $_clearField(115);
  @$pb.TagNumber(115)
  AccountRoomChangesStart ensureAccountRoomChangesStart() => $_ensure(66);

  @$pb.TagNumber(116)
  AccountRoomChangesReady get accountRoomChangesReady => $_getN(67);
  @$pb.TagNumber(116)
  set accountRoomChangesReady(AccountRoomChangesReady value) =>
      $_setField(116, value);
  @$pb.TagNumber(116)
  $core.bool hasAccountRoomChangesReady() => $_has(67);
  @$pb.TagNumber(116)
  void clearAccountRoomChangesReady() => $_clearField(116);
  @$pb.TagNumber(116)
  AccountRoomChangesReady ensureAccountRoomChangesReady() => $_ensure(67);

  @$pb.TagNumber(118)
  AccountRoomResyncRequired get accountRoomResyncRequired => $_getN(68);
  @$pb.TagNumber(118)
  set accountRoomResyncRequired(AccountRoomResyncRequired value) =>
      $_setField(118, value);
  @$pb.TagNumber(118)
  $core.bool hasAccountRoomResyncRequired() => $_has(68);
  @$pb.TagNumber(118)
  void clearAccountRoomResyncRequired() => $_clearField(118);
  @$pb.TagNumber(118)
  AccountRoomResyncRequired ensureAccountRoomResyncRequired() => $_ensure(68);

  @$pb.TagNumber(119)
  RoomLatestVisibleBatch get roomLatestVisibleBatch => $_getN(69);
  @$pb.TagNumber(119)
  set roomLatestVisibleBatch(RoomLatestVisibleBatch value) =>
      $_setField(119, value);
  @$pb.TagNumber(119)
  $core.bool hasRoomLatestVisibleBatch() => $_has(69);
  @$pb.TagNumber(119)
  void clearRoomLatestVisibleBatch() => $_clearField(119);
  @$pb.TagNumber(119)
  RoomLatestVisibleBatch ensureRoomLatestVisibleBatch() => $_ensure(69);

  @$pb.TagNumber(120)
  RoomLatestVisibleBatchResult get roomLatestVisibleBatchResult => $_getN(70);
  @$pb.TagNumber(120)
  set roomLatestVisibleBatchResult(RoomLatestVisibleBatchResult value) =>
      $_setField(120, value);
  @$pb.TagNumber(120)
  $core.bool hasRoomLatestVisibleBatchResult() => $_has(70);
  @$pb.TagNumber(120)
  void clearRoomLatestVisibleBatchResult() => $_clearField(120);
  @$pb.TagNumber(120)
  RoomLatestVisibleBatchResult ensureRoomLatestVisibleBatchResult() =>
      $_ensure(70);

  /// Optional, recipient-specific, ephemeral supplement; never a message ACK.
  @$pb.TagNumber(121)
  AuthorPresentationDelta get authorPresentationDelta => $_getN(71);
  @$pb.TagNumber(121)
  set authorPresentationDelta(AuthorPresentationDelta value) =>
      $_setField(121, value);
  @$pb.TagNumber(121)
  $core.bool hasAuthorPresentationDelta() => $_has(71);
  @$pb.TagNumber(121)
  void clearAuthorPresentationDelta() => $_clearField(121);
  @$pb.TagNumber(121)
  AuthorPresentationDelta ensureAuthorPresentationDelta() => $_ensure(71);

  @$pb.TagNumber(122)
  AuthorPresentationEnd get authorPresentationEnd => $_getN(72);
  @$pb.TagNumber(122)
  set authorPresentationEnd(AuthorPresentationEnd value) =>
      $_setField(122, value);
  @$pb.TagNumber(122)
  $core.bool hasAuthorPresentationEnd() => $_has(72);
  @$pb.TagNumber(122)
  void clearAuthorPresentationEnd() => $_clearField(122);
  @$pb.TagNumber(122)
  AuthorPresentationEnd ensureAuthorPresentationEnd() => $_ensure(72);

  @$pb.TagNumber(123)
  AuthorPresentationEnded get authorPresentationEnded => $_getN(73);
  @$pb.TagNumber(123)
  set authorPresentationEnded(AuthorPresentationEnded value) =>
      $_setField(123, value);
  @$pb.TagNumber(123)
  $core.bool hasAuthorPresentationEnded() => $_has(73);
  @$pb.TagNumber(123)
  void clearAuthorPresentationEnded() => $_clearField(123);
  @$pb.TagNumber(123)
  AuthorPresentationEnded ensureAuthorPresentationEnded() => $_ensure(73);

  @$pb.TagNumber(124)
  PersonalPreferenceReceipt get personalPreferenceReceipt => $_getN(74);
  @$pb.TagNumber(124)
  set personalPreferenceReceipt(PersonalPreferenceReceipt value) =>
      $_setField(124, value);
  @$pb.TagNumber(124)
  $core.bool hasPersonalPreferenceReceipt() => $_has(74);
  @$pb.TagNumber(124)
  void clearPersonalPreferenceReceipt() => $_clearField(124);
  @$pb.TagNumber(124)
  PersonalPreferenceReceipt ensurePersonalPreferenceReceipt() => $_ensure(74);

  @$pb.TagNumber(125)
  PresencePublicationControl get presencePublicationControl => $_getN(75);
  @$pb.TagNumber(125)
  set presencePublicationControl(PresencePublicationControl value) =>
      $_setField(125, value);
  @$pb.TagNumber(125)
  $core.bool hasPresencePublicationControl() => $_has(75);
  @$pb.TagNumber(125)
  void clearPresencePublicationControl() => $_clearField(125);
  @$pb.TagNumber(125)
  PresencePublicationControl ensurePresencePublicationControl() => $_ensure(75);

  @$pb.TagNumber(126)
  PresencePublicationControlled get presencePublicationControlled => $_getN(76);
  @$pb.TagNumber(126)
  set presencePublicationControlled(PresencePublicationControlled value) =>
      $_setField(126, value);
  @$pb.TagNumber(126)
  $core.bool hasPresencePublicationControlled() => $_has(76);
  @$pb.TagNumber(126)
  void clearPresencePublicationControlled() => $_clearField(126);
  @$pb.TagNumber(126)
  PresencePublicationControlled ensurePresencePublicationControlled() =>
      $_ensure(76);

  @$pb.TagNumber(127)
  MessageSendOperation get messageSendOperation => $_getN(77);
  @$pb.TagNumber(127)
  set messageSendOperation(MessageSendOperation value) =>
      $_setField(127, value);
  @$pb.TagNumber(127)
  $core.bool hasMessageSendOperation() => $_has(77);
  @$pb.TagNumber(127)
  void clearMessageSendOperation() => $_clearField(127);
  @$pb.TagNumber(127)
  MessageSendOperation ensureMessageSendOperation() => $_ensure(77);

  @$pb.TagNumber(128)
  MessageSendOperationRecover get messageSendOperationRecover => $_getN(78);
  @$pb.TagNumber(128)
  set messageSendOperationRecover(MessageSendOperationRecover value) =>
      $_setField(128, value);
  @$pb.TagNumber(128)
  $core.bool hasMessageSendOperationRecover() => $_has(78);
  @$pb.TagNumber(128)
  void clearMessageSendOperationRecover() => $_clearField(128);
  @$pb.TagNumber(128)
  MessageSendOperationRecover ensureMessageSendOperationRecover() =>
      $_ensure(78);

  @$pb.TagNumber(129)
  MessageSendOperationResult get messageSendOperationResult => $_getN(79);
  @$pb.TagNumber(129)
  set messageSendOperationResult(MessageSendOperationResult value) =>
      $_setField(129, value);
  @$pb.TagNumber(129)
  $core.bool hasMessageSendOperationResult() => $_has(79);
  @$pb.TagNumber(129)
  void clearMessageSendOperationResult() => $_clearField(129);
  @$pb.TagNumber(129)
  MessageSendOperationResult ensureMessageSendOperationResult() => $_ensure(79);

  @$pb.TagNumber(130)
  RealtimeCoverage get realtimeCoverage => $_getN(80);
  @$pb.TagNumber(130)
  set realtimeCoverage(RealtimeCoverage value) => $_setField(130, value);
  @$pb.TagNumber(130)
  $core.bool hasRealtimeCoverage() => $_has(80);
  @$pb.TagNumber(130)
  void clearRealtimeCoverage() => $_clearField(130);
  @$pb.TagNumber(130)
  RealtimeCoverage ensureRealtimeCoverage() => $_ensure(80);

  @$pb.TagNumber(131)
  DeviceRoomProgressReport get deviceRoomProgressReport => $_getN(81);
  @$pb.TagNumber(131)
  set deviceRoomProgressReport(DeviceRoomProgressReport value) =>
      $_setField(131, value);
  @$pb.TagNumber(131)
  $core.bool hasDeviceRoomProgressReport() => $_has(81);
  @$pb.TagNumber(131)
  void clearDeviceRoomProgressReport() => $_clearField(131);
  @$pb.TagNumber(131)
  DeviceRoomProgressReport ensureDeviceRoomProgressReport() => $_ensure(81);

  @$pb.TagNumber(132)
  DeviceRoomProgressRecorded get deviceRoomProgressRecorded => $_getN(82);
  @$pb.TagNumber(132)
  set deviceRoomProgressRecorded(DeviceRoomProgressRecorded value) =>
      $_setField(132, value);
  @$pb.TagNumber(132)
  $core.bool hasDeviceRoomProgressRecorded() => $_has(82);
  @$pb.TagNumber(132)
  void clearDeviceRoomProgressRecorded() => $_clearField(132);
  @$pb.TagNumber(132)
  DeviceRoomProgressRecorded ensureDeviceRoomProgressRecorded() => $_ensure(82);

  @$pb.TagNumber(133)
  AuthorPresentationReceipt get authorPresentationReceipt => $_getN(83);
  @$pb.TagNumber(133)
  set authorPresentationReceipt(AuthorPresentationReceipt value) =>
      $_setField(133, value);
  @$pb.TagNumber(133)
  $core.bool hasAuthorPresentationReceipt() => $_has(83);
  @$pb.TagNumber(133)
  void clearAuthorPresentationReceipt() => $_clearField(133);
  @$pb.TagNumber(133)
  AuthorPresentationReceipt ensureAuthorPresentationReceipt() => $_ensure(83);

  @$pb.TagNumber(134)
  AuthorPresentationReceipt get authorPresentationReceipted => $_getN(84);
  @$pb.TagNumber(134)
  set authorPresentationReceipted(AuthorPresentationReceipt value) =>
      $_setField(134, value);
  @$pb.TagNumber(134)
  $core.bool hasAuthorPresentationReceipted() => $_has(84);
  @$pb.TagNumber(134)
  void clearAuthorPresentationReceipted() => $_clearField(134);
  @$pb.TagNumber(134)
  AuthorPresentationReceipt ensureAuthorPresentationReceipted() => $_ensure(84);

  @$pb.TagNumber(135)
  AuthorPresentationInterests get authorPresentationInterests => $_getN(85);
  @$pb.TagNumber(135)
  set authorPresentationInterests(AuthorPresentationInterests value) =>
      $_setField(135, value);
  @$pb.TagNumber(135)
  $core.bool hasAuthorPresentationInterests() => $_has(85);
  @$pb.TagNumber(135)
  void clearAuthorPresentationInterests() => $_clearField(135);
  @$pb.TagNumber(135)
  AuthorPresentationInterests ensureAuthorPresentationInterests() =>
      $_ensure(85);

  @$pb.TagNumber(136)
  AuthorPresentationInterests get authorPresentationInterestsReceived =>
      $_getN(86);
  @$pb.TagNumber(136)
  set authorPresentationInterestsReceived(AuthorPresentationInterests value) =>
      $_setField(136, value);
  @$pb.TagNumber(136)
  $core.bool hasAuthorPresentationInterestsReceived() => $_has(86);
  @$pb.TagNumber(136)
  void clearAuthorPresentationInterestsReceived() => $_clearField(136);
  @$pb.TagNumber(136)
  AuthorPresentationInterests ensureAuthorPresentationInterestsReceived() =>
      $_ensure(86);

  @$pb.TagNumber(137)
  AuthorPresentationStart get authorPresentationStart => $_getN(87);
  @$pb.TagNumber(137)
  set authorPresentationStart(AuthorPresentationStart value) =>
      $_setField(137, value);
  @$pb.TagNumber(137)
  $core.bool hasAuthorPresentationStart() => $_has(87);
  @$pb.TagNumber(137)
  void clearAuthorPresentationStart() => $_clearField(137);
  @$pb.TagNumber(137)
  AuthorPresentationStart ensureAuthorPresentationStart() => $_ensure(87);

  @$pb.TagNumber(138)
  AuthorPresentationStart get authorPresentationStarted => $_getN(88);
  @$pb.TagNumber(138)
  set authorPresentationStarted(AuthorPresentationStart value) =>
      $_setField(138, value);
  @$pb.TagNumber(138)
  $core.bool hasAuthorPresentationStarted() => $_has(88);
  @$pb.TagNumber(138)
  void clearAuthorPresentationStarted() => $_clearField(138);
  @$pb.TagNumber(138)
  AuthorPresentationStart ensureAuthorPresentationStarted() => $_ensure(88);

  @$pb.TagNumber(139)
  GroupEventPullBatch get groupEventPullBatch => $_getN(89);
  @$pb.TagNumber(139)
  set groupEventPullBatch(GroupEventPullBatch value) => $_setField(139, value);
  @$pb.TagNumber(139)
  $core.bool hasGroupEventPullBatch() => $_has(89);
  @$pb.TagNumber(139)
  void clearGroupEventPullBatch() => $_clearField(139);
  @$pb.TagNumber(139)
  GroupEventPullBatch ensureGroupEventPullBatch() => $_ensure(89);

  @$pb.TagNumber(140)
  GroupEventPageBatch get groupEventPageBatch => $_getN(90);
  @$pb.TagNumber(140)
  set groupEventPageBatch(GroupEventPageBatch value) => $_setField(140, value);
  @$pb.TagNumber(140)
  $core.bool hasGroupEventPageBatch() => $_has(90);
  @$pb.TagNumber(140)
  void clearGroupEventPageBatch() => $_clearField(140);
  @$pb.TagNumber(140)
  GroupEventPageBatch ensureGroupEventPageBatch() => $_ensure(90);

  @$pb.TagNumber(141)
  GroupEventTailPull get groupEventTailPull => $_getN(91);
  @$pb.TagNumber(141)
  set groupEventTailPull(GroupEventTailPull value) => $_setField(141, value);
  @$pb.TagNumber(141)
  $core.bool hasGroupEventTailPull() => $_has(91);
  @$pb.TagNumber(141)
  void clearGroupEventTailPull() => $_clearField(141);
  @$pb.TagNumber(141)
  GroupEventTailPull ensureGroupEventTailPull() => $_ensure(91);

  @$pb.TagNumber(142)
  GroupEventTailPage get groupEventTailPage => $_getN(92);
  @$pb.TagNumber(142)
  set groupEventTailPage(GroupEventTailPage value) => $_setField(142, value);
  @$pb.TagNumber(142)
  $core.bool hasGroupEventTailPage() => $_has(92);
  @$pb.TagNumber(142)
  void clearGroupEventTailPage() => $_clearField(142);
  @$pb.TagNumber(142)
  GroupEventTailPage ensureGroupEventTailPage() => $_ensure(92);

  /// Realtime 1v1 & future group audio/video call signaling (150..169)
  @$pb.TagNumber(150)
  CallCreate get callCreate => $_getN(93);
  @$pb.TagNumber(150)
  set callCreate(CallCreate value) => $_setField(150, value);
  @$pb.TagNumber(150)
  $core.bool hasCallCreate() => $_has(93);
  @$pb.TagNumber(150)
  void clearCallCreate() => $_clearField(150);
  @$pb.TagNumber(150)
  CallCreate ensureCallCreate() => $_ensure(93);

  @$pb.TagNumber(151)
  CallCreated get callCreated => $_getN(94);
  @$pb.TagNumber(151)
  set callCreated(CallCreated value) => $_setField(151, value);
  @$pb.TagNumber(151)
  $core.bool hasCallCreated() => $_has(94);
  @$pb.TagNumber(151)
  void clearCallCreated() => $_clearField(151);
  @$pb.TagNumber(151)
  CallCreated ensureCallCreated() => $_ensure(94);

  /// Server initiated, request_id = 0.
  @$pb.TagNumber(152)
  CallIncoming get callIncoming => $_getN(95);
  @$pb.TagNumber(152)
  set callIncoming(CallIncoming value) => $_setField(152, value);
  @$pb.TagNumber(152)
  $core.bool hasCallIncoming() => $_has(95);
  @$pb.TagNumber(152)
  void clearCallIncoming() => $_clearField(152);
  @$pb.TagNumber(152)
  CallIncoming ensureCallIncoming() => $_ensure(95);

  @$pb.TagNumber(153)
  CallAccept get callAccept => $_getN(96);
  @$pb.TagNumber(153)
  set callAccept(CallAccept value) => $_setField(153, value);
  @$pb.TagNumber(153)
  $core.bool hasCallAccept() => $_has(96);
  @$pb.TagNumber(153)
  void clearCallAccept() => $_clearField(153);
  @$pb.TagNumber(153)
  CallAccept ensureCallAccept() => $_ensure(96);

  @$pb.TagNumber(154)
  CallAccepted get callAccepted => $_getN(97);
  @$pb.TagNumber(154)
  set callAccepted(CallAccepted value) => $_setField(154, value);
  @$pb.TagNumber(154)
  $core.bool hasCallAccepted() => $_has(97);
  @$pb.TagNumber(154)
  void clearCallAccepted() => $_clearField(154);
  @$pb.TagNumber(154)
  CallAccepted ensureCallAccepted() => $_ensure(97);

  @$pb.TagNumber(155)
  CallReject get callReject => $_getN(98);
  @$pb.TagNumber(155)
  set callReject(CallReject value) => $_setField(155, value);
  @$pb.TagNumber(155)
  $core.bool hasCallReject() => $_has(98);
  @$pb.TagNumber(155)
  void clearCallReject() => $_clearField(155);
  @$pb.TagNumber(155)
  CallReject ensureCallReject() => $_ensure(98);

  @$pb.TagNumber(156)
  CallCancel get callCancel => $_getN(99);
  @$pb.TagNumber(156)
  set callCancel(CallCancel value) => $_setField(156, value);
  @$pb.TagNumber(156)
  $core.bool hasCallCancel() => $_has(99);
  @$pb.TagNumber(156)
  void clearCallCancel() => $_clearField(156);
  @$pb.TagNumber(156)
  CallCancel ensureCallCancel() => $_ensure(99);

  @$pb.TagNumber(157)
  CallHangup get callHangup => $_getN(100);
  @$pb.TagNumber(157)
  set callHangup(CallHangup value) => $_setField(157, value);
  @$pb.TagNumber(157)
  $core.bool hasCallHangup() => $_has(100);
  @$pb.TagNumber(157)
  void clearCallHangup() => $_clearField(157);
  @$pb.TagNumber(157)
  CallHangup ensureCallHangup() => $_ensure(100);

  /// Server initiated, request_id = 0.
  @$pb.TagNumber(158)
  CallEnded get callEnded => $_getN(101);
  @$pb.TagNumber(158)
  set callEnded(CallEnded value) => $_setField(158, value);
  @$pb.TagNumber(158)
  $core.bool hasCallEnded() => $_has(101);
  @$pb.TagNumber(158)
  void clearCallEnded() => $_clearField(158);
  @$pb.TagNumber(158)
  CallEnded ensureCallEnded() => $_ensure(101);

  /// Server initiated, request_id = 0. Dismisses ringing on sibling devices.
  @$pb.TagNumber(159)
  CallDismissed get callDismissed => $_getN(102);
  @$pb.TagNumber(159)
  set callDismissed(CallDismissed value) => $_setField(159, value);
  @$pb.TagNumber(159)
  $core.bool hasCallDismissed() => $_has(102);
  @$pb.TagNumber(159)
  void clearCallDismissed() => $_clearField(159);
  @$pb.TagNumber(159)
  CallDismissed ensureCallDismissed() => $_ensure(102);

  @$pb.TagNumber(160)
  CallMediaUpgradeRequest get callMediaUpgradeRequest => $_getN(103);
  @$pb.TagNumber(160)
  set callMediaUpgradeRequest(CallMediaUpgradeRequest value) =>
      $_setField(160, value);
  @$pb.TagNumber(160)
  $core.bool hasCallMediaUpgradeRequest() => $_has(103);
  @$pb.TagNumber(160)
  void clearCallMediaUpgradeRequest() => $_clearField(160);
  @$pb.TagNumber(160)
  CallMediaUpgradeRequest ensureCallMediaUpgradeRequest() => $_ensure(103);

  /// Server initiated, request_id = 0.
  @$pb.TagNumber(161)
  CallMediaUpgradeRequested get callMediaUpgradeRequested => $_getN(104);
  @$pb.TagNumber(161)
  set callMediaUpgradeRequested(CallMediaUpgradeRequested value) =>
      $_setField(161, value);
  @$pb.TagNumber(161)
  $core.bool hasCallMediaUpgradeRequested() => $_has(104);
  @$pb.TagNumber(161)
  void clearCallMediaUpgradeRequested() => $_clearField(161);
  @$pb.TagNumber(161)
  CallMediaUpgradeRequested ensureCallMediaUpgradeRequested() => $_ensure(104);

  @$pb.TagNumber(162)
  CallMediaUpgradeRespond get callMediaUpgradeRespond => $_getN(105);
  @$pb.TagNumber(162)
  set callMediaUpgradeRespond(CallMediaUpgradeRespond value) =>
      $_setField(162, value);
  @$pb.TagNumber(162)
  $core.bool hasCallMediaUpgradeRespond() => $_has(105);
  @$pb.TagNumber(162)
  void clearCallMediaUpgradeRespond() => $_clearField(162);
  @$pb.TagNumber(162)
  CallMediaUpgradeRespond ensureCallMediaUpgradeRespond() => $_ensure(105);

  /// Server initiated, request_id = 0.
  @$pb.TagNumber(163)
  CallMediaUpgradeResponded get callMediaUpgradeResponded => $_getN(106);
  @$pb.TagNumber(163)
  set callMediaUpgradeResponded(CallMediaUpgradeResponded value) =>
      $_setField(163, value);
  @$pb.TagNumber(163)
  $core.bool hasCallMediaUpgradeResponded() => $_has(106);
  @$pb.TagNumber(163)
  void clearCallMediaUpgradeResponded() => $_clearField(163);
  @$pb.TagNumber(163)
  CallMediaUpgradeResponded ensureCallMediaUpgradeResponded() => $_ensure(106);

  @$pb.TagNumber(164)
  CallMediaDowngrade get callMediaDowngrade => $_getN(107);
  @$pb.TagNumber(164)
  set callMediaDowngrade(CallMediaDowngrade value) => $_setField(164, value);
  @$pb.TagNumber(164)
  $core.bool hasCallMediaDowngrade() => $_has(107);
  @$pb.TagNumber(164)
  void clearCallMediaDowngrade() => $_clearField(164);
  @$pb.TagNumber(164)
  CallMediaDowngrade ensureCallMediaDowngrade() => $_ensure(107);

  /// Server initiated, request_id = 0.
  @$pb.TagNumber(165)
  CallMediaDowngraded get callMediaDowngraded => $_getN(108);
  @$pb.TagNumber(165)
  set callMediaDowngraded(CallMediaDowngraded value) => $_setField(165, value);
  @$pb.TagNumber(165)
  $core.bool hasCallMediaDowngraded() => $_has(108);
  @$pb.TagNumber(165)
  void clearCallMediaDowngraded() => $_clearField(165);
  @$pb.TagNumber(165)
  CallMediaDowngraded ensureCallMediaDowngraded() => $_ensure(108);

  @$pb.TagNumber(166)
  CallRenewMediaGrant get callRenewMediaGrant => $_getN(109);
  @$pb.TagNumber(166)
  set callRenewMediaGrant(CallRenewMediaGrant value) => $_setField(166, value);
  @$pb.TagNumber(166)
  $core.bool hasCallRenewMediaGrant() => $_has(109);
  @$pb.TagNumber(166)
  void clearCallRenewMediaGrant() => $_clearField(166);
  @$pb.TagNumber(166)
  CallRenewMediaGrant ensureCallRenewMediaGrant() => $_ensure(109);

  @$pb.TagNumber(167)
  CallMediaGrantRenewed get callMediaGrantRenewed => $_getN(110);
  @$pb.TagNumber(167)
  set callMediaGrantRenewed(CallMediaGrantRenewed value) =>
      $_setField(167, value);
  @$pb.TagNumber(167)
  $core.bool hasCallMediaGrantRenewed() => $_has(110);
  @$pb.TagNumber(167)
  void clearCallMediaGrantRenewed() => $_clearField(167);
  @$pb.TagNumber(167)
  CallMediaGrantRenewed ensureCallMediaGrantRenewed() => $_ensure(110);

  @$pb.TagNumber(168)
  CallSyncActive get callSyncActive => $_getN(111);
  @$pb.TagNumber(168)
  set callSyncActive(CallSyncActive value) => $_setField(168, value);
  @$pb.TagNumber(168)
  $core.bool hasCallSyncActive() => $_has(111);
  @$pb.TagNumber(168)
  void clearCallSyncActive() => $_clearField(168);
  @$pb.TagNumber(168)
  CallSyncActive ensureCallSyncActive() => $_ensure(111);

  @$pb.TagNumber(169)
  CallActiveState get callActiveState => $_getN(112);
  @$pb.TagNumber(169)
  set callActiveState(CallActiveState value) => $_setField(169, value);
  @$pb.TagNumber(169)
  $core.bool hasCallActiveState() => $_has(112);
  @$pb.TagNumber(169)
  void clearCallActiveState() => $_clearField(169);
  @$pb.TagNumber(169)
  CallActiveState ensureCallActiveState() => $_ensure(112);
}

class SetConversationState extends $pb.GeneratedMessage {
  factory SetConversationState({
    $core.List<$core.int>? operationId,
    $core.List<$core.int>? roomId,
    $core.bool? isPinned,
    $core.bool? isArchived,
    $fixnum.Int64? muteUntilMs,
    $fixnum.Int64? expectedRevision,
    $fixnum.Int64? firstSubmissionDeadlineMs,
  }) {
    final result = SetConversationState._();
    if (operationId != null) result.operationId = operationId;
    if (roomId != null) result.roomId = roomId;
    if (isPinned != null) result.isPinned = isPinned;
    if (isArchived != null) result.isArchived = isArchived;
    if (muteUntilMs != null) result.muteUntilMs = muteUntilMs;
    if (expectedRevision != null) result.expectedRevision = expectedRevision;
    if (firstSubmissionDeadlineMs != null)
      result.firstSubmissionDeadlineMs = firstSubmissionDeadlineMs;
    return result;
  }

  SetConversationState._();

  factory SetConversationState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetConversationState()..mergeFromBuffer(data, registry);
  factory SetConversationState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetConversationState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetConversationState',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SetConversationState.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'operationId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'isPinned')
    ..aOB(4, _omitFieldNames ? '' : 'isArchived')
    ..aInt64(5, _omitFieldNames ? '' : 'muteUntilMs')
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'expectedRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(7, _omitFieldNames ? '' : 'firstSubmissionDeadlineMs',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetConversationState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetConversationState copyWith(void Function(SetConversationState) updates) =>
      super.copyWith((message) => updates(message as SetConversationState))
          as SetConversationState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetConversationState() / SetConversationState.new instead')
  static SetConversationState create() => SetConversationState._();
  static $pb.GeneratedMessage $_createMessage() => SetConversationState._();
  @$core.override
  SetConversationState createEmptyInstance() => SetConversationState._();
  @$core.pragma('dart2js:noInline')
  static SetConversationState getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetConversationState>(
          SetConversationState.$_createMessage);
  static SetConversationState? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get operationId => $_getN(0);
  @$pb.TagNumber(1)
  set operationId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOperationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearOperationId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isPinned => $_getBF(2);
  @$pb.TagNumber(3)
  set isPinned($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsPinned() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsPinned() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get isArchived => $_getBF(3);
  @$pb.TagNumber(4)
  set isArchived($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasIsArchived() => $_has(3);
  @$pb.TagNumber(4)
  void clearIsArchived() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get muteUntilMs => $_getI64(4);
  @$pb.TagNumber(5)
  set muteUntilMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMuteUntilMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearMuteUntilMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get expectedRevision => $_getI64(5);
  @$pb.TagNumber(6)
  set expectedRevision($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasExpectedRevision() => $_has(5);
  @$pb.TagNumber(6)
  void clearExpectedRevision() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get firstSubmissionDeadlineMs => $_getI64(6);
  @$pb.TagNumber(7)
  set firstSubmissionDeadlineMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasFirstSubmissionDeadlineMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearFirstSubmissionDeadlineMs() => $_clearField(7);
}

class ConversationStateSet extends $pb.GeneratedMessage {
  factory ConversationStateSet({
    $core.List<$core.int>? roomId,
    $core.bool? isPinned,
    $core.bool? isArchived,
    $fixnum.Int64? muteUntilMs,
    $fixnum.Int64? updatedAtMs,
    $fixnum.Int64? revision,
  }) {
    final result = ConversationStateSet._();
    if (roomId != null) result.roomId = roomId;
    if (isPinned != null) result.isPinned = isPinned;
    if (isArchived != null) result.isArchived = isArchived;
    if (muteUntilMs != null) result.muteUntilMs = muteUntilMs;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    if (revision != null) result.revision = revision;
    return result;
  }

  ConversationStateSet._();

  factory ConversationStateSet.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConversationStateSet()..mergeFromBuffer(data, registry);
  factory ConversationStateSet.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConversationStateSet()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConversationStateSet',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ConversationStateSet.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'isPinned')
    ..aOB(3, _omitFieldNames ? '' : 'isArchived')
    ..aInt64(4, _omitFieldNames ? '' : 'muteUntilMs')
    ..aInt64(5, _omitFieldNames ? '' : 'updatedAtMs')
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConversationStateSet clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConversationStateSet copyWith(void Function(ConversationStateSet) updates) =>
      super.copyWith((message) => updates(message as ConversationStateSet))
          as ConversationStateSet;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ConversationStateSet() / ConversationStateSet.new instead')
  static ConversationStateSet create() => ConversationStateSet._();
  static $pb.GeneratedMessage $_createMessage() => ConversationStateSet._();
  @$core.override
  ConversationStateSet createEmptyInstance() => ConversationStateSet._();
  @$core.pragma('dart2js:noInline')
  static ConversationStateSet getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConversationStateSet>(
          ConversationStateSet.$_createMessage);
  static ConversationStateSet? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isPinned => $_getBF(1);
  @$pb.TagNumber(2)
  set isPinned($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsPinned() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsPinned() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isArchived => $_getBF(2);
  @$pb.TagNumber(3)
  set isArchived($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsArchived() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsArchived() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get muteUntilMs => $_getI64(3);
  @$pb.TagNumber(4)
  set muteUntilMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMuteUntilMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearMuteUntilMs() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get updatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUpdatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearUpdatedAtMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get revision => $_getI64(5);
  @$pb.TagNumber(6)
  set revision($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRevision() => $_has(5);
  @$pb.TagNumber(6)
  void clearRevision() => $_clearField(6);
}

enum PersonalPreferenceReceipt_Outcome {
  conversationState,
  rejected,
  closed,
  notSet
}

class PersonalPreferenceReceipt extends $pb.GeneratedMessage {
  factory PersonalPreferenceReceipt({
    $core.List<$core.int>? actorUserId,
    $core.List<$core.int>? operationId,
    $core.List<$core.int>? roomId,
    PersonalPreferenceReceipt_Kind? kind,
    $core.int? fingerprintVersion,
    $core.List<$core.int>? fingerprint,
    $fixnum.Int64? resolvedAtMs,
    ConversationStateSet? conversationState,
    PersonalPreferenceRejection? rejected,
    $core.bool? closed,
  }) {
    final result = PersonalPreferenceReceipt._();
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (operationId != null) result.operationId = operationId;
    if (roomId != null) result.roomId = roomId;
    if (kind != null) result.kind = kind;
    if (fingerprintVersion != null)
      result.fingerprintVersion = fingerprintVersion;
    if (fingerprint != null) result.fingerprint = fingerprint;
    if (resolvedAtMs != null) result.resolvedAtMs = resolvedAtMs;
    if (conversationState != null) result.conversationState = conversationState;
    if (rejected != null) result.rejected = rejected;
    if (closed != null) result.closed = closed;
    return result;
  }

  PersonalPreferenceReceipt._();

  factory PersonalPreferenceReceipt.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalPreferenceReceipt()..mergeFromBuffer(data, registry);
  factory PersonalPreferenceReceipt.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalPreferenceReceipt()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, PersonalPreferenceReceipt_Outcome>
      _PersonalPreferenceReceipt_OutcomeByTag = {
    9: PersonalPreferenceReceipt_Outcome.conversationState,
    11: PersonalPreferenceReceipt_Outcome.rejected,
    12: PersonalPreferenceReceipt_Outcome.closed,
    0: PersonalPreferenceReceipt_Outcome.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalPreferenceReceipt',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalPreferenceReceipt.$_createMessage)
    ..oo(0, [9, 11, 12])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'operationId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<PersonalPreferenceReceipt_Kind>(5, _omitFieldNames ? '' : 'kind',
        enumValues: PersonalPreferenceReceipt_Kind.values)
    ..aI(6, _omitFieldNames ? '' : 'fingerprintVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        7, _omitFieldNames ? '' : 'fingerprint', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'resolvedAtMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<ConversationStateSet>(9, _omitFieldNames ? '' : 'conversationState',
        subBuilder: ConversationStateSet.$_createMessage)
    ..aOM<PersonalPreferenceRejection>(11, _omitFieldNames ? '' : 'rejected',
        subBuilder: PersonalPreferenceRejection.$_createMessage)
    ..aOB(12, _omitFieldNames ? '' : 'closed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalPreferenceReceipt clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalPreferenceReceipt copyWith(
          void Function(PersonalPreferenceReceipt) updates) =>
      super.copyWith((message) => updates(message as PersonalPreferenceReceipt))
          as PersonalPreferenceReceipt;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalPreferenceReceipt() / PersonalPreferenceReceipt.new instead')
  static PersonalPreferenceReceipt create() => PersonalPreferenceReceipt._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalPreferenceReceipt._();
  @$core.override
  PersonalPreferenceReceipt createEmptyInstance() =>
      PersonalPreferenceReceipt._();
  @$core.pragma('dart2js:noInline')
  static PersonalPreferenceReceipt getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalPreferenceReceipt>(
          PersonalPreferenceReceipt.$_createMessage);
  static PersonalPreferenceReceipt? _defaultInstance;

  @$pb.TagNumber(9)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  PersonalPreferenceReceipt_Outcome whichOutcome() =>
      _PersonalPreferenceReceipt_OutcomeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(9)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  void clearOutcome() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get actorUserId => $_getN(0);
  @$pb.TagNumber(1)
  set actorUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasActorUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearActorUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get operationId => $_getN(1);
  @$pb.TagNumber(2)
  set operationId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOperationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearOperationId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get roomId => $_getN(2);
  @$pb.TagNumber(3)
  set roomId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRoomId() => $_has(2);
  @$pb.TagNumber(3)
  void clearRoomId() => $_clearField(3);

  @$pb.TagNumber(5)
  PersonalPreferenceReceipt_Kind get kind => $_getN(3);
  @$pb.TagNumber(5)
  set kind(PersonalPreferenceReceipt_Kind value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasKind() => $_has(3);
  @$pb.TagNumber(5)
  void clearKind() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get fingerprintVersion => $_getIZ(4);
  @$pb.TagNumber(6)
  set fingerprintVersion($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(6)
  $core.bool hasFingerprintVersion() => $_has(4);
  @$pb.TagNumber(6)
  void clearFingerprintVersion() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.List<$core.int> get fingerprint => $_getN(5);
  @$pb.TagNumber(7)
  set fingerprint($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(7)
  $core.bool hasFingerprint() => $_has(5);
  @$pb.TagNumber(7)
  void clearFingerprint() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get resolvedAtMs => $_getI64(6);
  @$pb.TagNumber(8)
  set resolvedAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(8)
  $core.bool hasResolvedAtMs() => $_has(6);
  @$pb.TagNumber(8)
  void clearResolvedAtMs() => $_clearField(8);

  @$pb.TagNumber(9)
  ConversationStateSet get conversationState => $_getN(7);
  @$pb.TagNumber(9)
  set conversationState(ConversationStateSet value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasConversationState() => $_has(7);
  @$pb.TagNumber(9)
  void clearConversationState() => $_clearField(9);
  @$pb.TagNumber(9)
  ConversationStateSet ensureConversationState() => $_ensure(7);

  @$pb.TagNumber(11)
  PersonalPreferenceRejection get rejected => $_getN(8);
  @$pb.TagNumber(11)
  set rejected(PersonalPreferenceRejection value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasRejected() => $_has(8);
  @$pb.TagNumber(11)
  void clearRejected() => $_clearField(11);
  @$pb.TagNumber(11)
  PersonalPreferenceRejection ensureRejected() => $_ensure(8);

  @$pb.TagNumber(12)
  $core.bool get closed => $_getBF(9);
  @$pb.TagNumber(12)
  set closed($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(12)
  $core.bool hasClosed() => $_has(9);
  @$pb.TagNumber(12)
  void clearClosed() => $_clearField(12);
}

class PersonalPreferenceRejection extends $pb.GeneratedMessage {
  factory PersonalPreferenceRejection({
    PersonalPreferenceRejection_Reason? reason,
    $fixnum.Int64? currentRevision,
  }) {
    final result = PersonalPreferenceRejection._();
    if (reason != null) result.reason = reason;
    if (currentRevision != null) result.currentRevision = currentRevision;
    return result;
  }

  PersonalPreferenceRejection._();

  factory PersonalPreferenceRejection.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalPreferenceRejection()..mergeFromBuffer(data, registry);
  factory PersonalPreferenceRejection.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalPreferenceRejection()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalPreferenceRejection',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalPreferenceRejection.$_createMessage)
    ..aE<PersonalPreferenceRejection_Reason>(1, _omitFieldNames ? '' : 'reason',
        enumValues: PersonalPreferenceRejection_Reason.values)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'currentRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalPreferenceRejection clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalPreferenceRejection copyWith(
          void Function(PersonalPreferenceRejection) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalPreferenceRejection))
          as PersonalPreferenceRejection;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalPreferenceRejection() / PersonalPreferenceRejection.new instead')
  static PersonalPreferenceRejection create() =>
      PersonalPreferenceRejection._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalPreferenceRejection._();
  @$core.override
  PersonalPreferenceRejection createEmptyInstance() =>
      PersonalPreferenceRejection._();
  @$core.pragma('dart2js:noInline')
  static PersonalPreferenceRejection getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalPreferenceRejection>(
          PersonalPreferenceRejection.$_createMessage);
  static PersonalPreferenceRejection? _defaultInstance;

  @$pb.TagNumber(1)
  PersonalPreferenceRejection_Reason get reason => $_getN(0);
  @$pb.TagNumber(1)
  set reason(PersonalPreferenceRejection_Reason value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasReason() => $_has(0);
  @$pb.TagNumber(1)
  void clearReason() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get currentRevision => $_getI64(1);
  @$pb.TagNumber(2)
  set currentRevision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCurrentRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearCurrentRevision() => $_clearField(2);
}

class PinnedMessageChanged extends $pb.GeneratedMessage {
  factory PinnedMessageChanged({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $core.bool? isPinned,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PinnedMessageChanged._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (isPinned != null) result.isPinned = isPinned;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PinnedMessageChanged._();

  factory PinnedMessageChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PinnedMessageChanged()..mergeFromBuffer(data, registry);
  factory PinnedMessageChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PinnedMessageChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PinnedMessageChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PinnedMessageChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'isPinned')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(5, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PinnedMessageChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PinnedMessageChanged copyWith(void Function(PinnedMessageChanged) updates) =>
      super.copyWith((message) => updates(message as PinnedMessageChanged))
          as PinnedMessageChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PinnedMessageChanged() / PinnedMessageChanged.new instead')
  static PinnedMessageChanged create() => PinnedMessageChanged._();
  static $pb.GeneratedMessage $_createMessage() => PinnedMessageChanged._();
  @$core.override
  PinnedMessageChanged createEmptyInstance() => PinnedMessageChanged._();
  @$core.pragma('dart2js:noInline')
  static PinnedMessageChanged getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PinnedMessageChanged>(
          PinnedMessageChanged.$_createMessage);
  static PinnedMessageChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isPinned => $_getBF(2);
  @$pb.TagNumber(3)
  set isPinned($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsPinned() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsPinned() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get updatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUpdatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearUpdatedAtMs() => $_clearField(5);
}

class GroupAnnouncementChanged extends $pb.GeneratedMessage {
  factory GroupAnnouncementChanged({
    $core.List<$core.int>? roomId,
    $core.String? body,
    $fixnum.Int64? revision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = GroupAnnouncementChanged._();
    if (roomId != null) result.roomId = roomId;
    if (body != null) result.body = body;
    if (revision != null) result.revision = revision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  GroupAnnouncementChanged._();

  factory GroupAnnouncementChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupAnnouncementChanged()..mergeFromBuffer(data, registry);
  factory GroupAnnouncementChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupAnnouncementChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupAnnouncementChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupAnnouncementChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'body')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(5, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupAnnouncementChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupAnnouncementChanged copyWith(
          void Function(GroupAnnouncementChanged) updates) =>
      super.copyWith((message) => updates(message as GroupAnnouncementChanged))
          as GroupAnnouncementChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupAnnouncementChanged() / GroupAnnouncementChanged.new instead')
  static GroupAnnouncementChanged create() => GroupAnnouncementChanged._();
  static $pb.GeneratedMessage $_createMessage() => GroupAnnouncementChanged._();
  @$core.override
  GroupAnnouncementChanged createEmptyInstance() =>
      GroupAnnouncementChanged._();
  @$core.pragma('dart2js:noInline')
  static GroupAnnouncementChanged getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupAnnouncementChanged>(
          GroupAnnouncementChanged.$_createMessage);
  static GroupAnnouncementChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get body => $_getSZ(1);
  @$pb.TagNumber(2)
  set body($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBody() => $_has(1);
  @$pb.TagNumber(2)
  void clearBody() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get revision => $_getI64(2);
  @$pb.TagNumber(3)
  set revision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get updatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUpdatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearUpdatedAtMs() => $_clearField(5);
}

class GetGroupRolePolicyBaseline extends $pb.GeneratedMessage {
  factory GetGroupRolePolicyBaseline({
    $core.List<$core.int>? roomId,
  }) {
    final result = GetGroupRolePolicyBaseline._();
    if (roomId != null) result.roomId = roomId;
    return result;
  }

  GetGroupRolePolicyBaseline._();

  factory GetGroupRolePolicyBaseline.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetGroupRolePolicyBaseline()..mergeFromBuffer(data, registry);
  factory GetGroupRolePolicyBaseline.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetGroupRolePolicyBaseline()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetGroupRolePolicyBaseline',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GetGroupRolePolicyBaseline.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetGroupRolePolicyBaseline clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetGroupRolePolicyBaseline copyWith(
          void Function(GetGroupRolePolicyBaseline) updates) =>
      super.copyWith(
              (message) => updates(message as GetGroupRolePolicyBaseline))
          as GetGroupRolePolicyBaseline;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetGroupRolePolicyBaseline() / GetGroupRolePolicyBaseline.new instead')
  static GetGroupRolePolicyBaseline create() => GetGroupRolePolicyBaseline._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetGroupRolePolicyBaseline._();
  @$core.override
  GetGroupRolePolicyBaseline createEmptyInstance() =>
      GetGroupRolePolicyBaseline._();
  @$core.pragma('dart2js:noInline')
  static GetGroupRolePolicyBaseline getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetGroupRolePolicyBaseline>(
          GetGroupRolePolicyBaseline.$_createMessage);
  static GetGroupRolePolicyBaseline? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);
}

class GroupRolePolicy extends $pb.GeneratedMessage {
  factory GroupRolePolicy({
    RoomMembershipRole? role,
    $core.Iterable<GroupPermissionKind>? permissions,
  }) {
    final result = GroupRolePolicy._();
    if (role != null) result.role = role;
    if (permissions != null) result.permissions.addAll(permissions);
    return result;
  }

  GroupRolePolicy._();

  factory GroupRolePolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupRolePolicy()..mergeFromBuffer(data, registry);
  factory GroupRolePolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupRolePolicy()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupRolePolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupRolePolicy.$_createMessage)
    ..aE<RoomMembershipRole>(1, _omitFieldNames ? '' : 'role',
        enumValues: RoomMembershipRole.values)
    ..pc<GroupPermissionKind>(
        2, _omitFieldNames ? '' : 'permissions', $pb.PbFieldType.KE,
        valueOf: GroupPermissionKind.valueOf,
        enumValues: GroupPermissionKind.values,
        defaultEnumValue: GroupPermissionKind.GROUP_PERMISSION_KIND_UNSPECIFIED)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupRolePolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupRolePolicy copyWith(void Function(GroupRolePolicy) updates) =>
      super.copyWith((message) => updates(message as GroupRolePolicy))
          as GroupRolePolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupRolePolicy() / GroupRolePolicy.new instead')
  static GroupRolePolicy create() => GroupRolePolicy._();
  static $pb.GeneratedMessage $_createMessage() => GroupRolePolicy._();
  @$core.override
  GroupRolePolicy createEmptyInstance() => GroupRolePolicy._();
  @$core.pragma('dart2js:noInline')
  static GroupRolePolicy getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupRolePolicy>(
          GroupRolePolicy.$_createMessage);
  static GroupRolePolicy? _defaultInstance;

  @$pb.TagNumber(1)
  RoomMembershipRole get role => $_getN(0);
  @$pb.TagNumber(1)
  set role(RoomMembershipRole value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRole() => $_has(0);
  @$pb.TagNumber(1)
  void clearRole() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<GroupPermissionKind> get permissions => $_getList(1);
}

class GroupRolePolicyBaseline extends $pb.GeneratedMessage {
  factory GroupRolePolicyBaseline({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? permissionRevision,
    $fixnum.Int64? membershipRevision,
    $fixnum.Int64? roomSequence,
    $core.Iterable<GroupRolePolicy>? policies,
  }) {
    final result = GroupRolePolicyBaseline._();
    if (roomId != null) result.roomId = roomId;
    if (permissionRevision != null)
      result.permissionRevision = permissionRevision;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (policies != null) result.policies.addAll(policies);
    return result;
  }

  GroupRolePolicyBaseline._();

  factory GroupRolePolicyBaseline.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupRolePolicyBaseline()..mergeFromBuffer(data, registry);
  factory GroupRolePolicyBaseline.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupRolePolicyBaseline()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupRolePolicyBaseline',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupRolePolicyBaseline.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'permissionRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<GroupRolePolicy>(5, _omitFieldNames ? '' : 'policies',
        subBuilder: GroupRolePolicy.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupRolePolicyBaseline clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupRolePolicyBaseline copyWith(
          void Function(GroupRolePolicyBaseline) updates) =>
      super.copyWith((message) => updates(message as GroupRolePolicyBaseline))
          as GroupRolePolicyBaseline;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupRolePolicyBaseline() / GroupRolePolicyBaseline.new instead')
  static GroupRolePolicyBaseline create() => GroupRolePolicyBaseline._();
  static $pb.GeneratedMessage $_createMessage() => GroupRolePolicyBaseline._();
  @$core.override
  GroupRolePolicyBaseline createEmptyInstance() => GroupRolePolicyBaseline._();
  @$core.pragma('dart2js:noInline')
  static GroupRolePolicyBaseline getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupRolePolicyBaseline>(
          GroupRolePolicyBaseline.$_createMessage);
  static GroupRolePolicyBaseline? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get permissionRevision => $_getI64(1);
  @$pb.TagNumber(2)
  set permissionRevision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPermissionRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearPermissionRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get membershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<GroupRolePolicy> get policies => $_getList(4);
}

class GroupRolePermissionsChanged extends $pb.GeneratedMessage {
  factory GroupRolePermissionsChanged({
    $core.List<$core.int>? roomId,
    RoomMembershipRole? role,
    $core.Iterable<GroupPermissionKind>? permissions,
    $fixnum.Int64? revision,
    $fixnum.Int64? roomSequence,
  }) {
    final result = GroupRolePermissionsChanged._();
    if (roomId != null) result.roomId = roomId;
    if (role != null) result.role = role;
    if (permissions != null) result.permissions.addAll(permissions);
    if (revision != null) result.revision = revision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    return result;
  }

  GroupRolePermissionsChanged._();

  factory GroupRolePermissionsChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupRolePermissionsChanged()..mergeFromBuffer(data, registry);
  factory GroupRolePermissionsChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupRolePermissionsChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupRolePermissionsChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupRolePermissionsChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<RoomMembershipRole>(2, _omitFieldNames ? '' : 'role',
        enumValues: RoomMembershipRole.values)
    ..pc<GroupPermissionKind>(
        3, _omitFieldNames ? '' : 'permissions', $pb.PbFieldType.KE,
        valueOf: GroupPermissionKind.valueOf,
        enumValues: GroupPermissionKind.values,
        defaultEnumValue: GroupPermissionKind.GROUP_PERMISSION_KIND_UNSPECIFIED)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupRolePermissionsChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupRolePermissionsChanged copyWith(
          void Function(GroupRolePermissionsChanged) updates) =>
      super.copyWith(
              (message) => updates(message as GroupRolePermissionsChanged))
          as GroupRolePermissionsChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupRolePermissionsChanged() / GroupRolePermissionsChanged.new instead')
  static GroupRolePermissionsChanged create() =>
      GroupRolePermissionsChanged._();
  static $pb.GeneratedMessage $_createMessage() =>
      GroupRolePermissionsChanged._();
  @$core.override
  GroupRolePermissionsChanged createEmptyInstance() =>
      GroupRolePermissionsChanged._();
  @$core.pragma('dart2js:noInline')
  static GroupRolePermissionsChanged getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupRolePermissionsChanged>(
          GroupRolePermissionsChanged.$_createMessage);
  static GroupRolePermissionsChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  RoomMembershipRole get role => $_getN(1);
  @$pb.TagNumber(2)
  set role(RoomMembershipRole value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearRole() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<GroupPermissionKind> get permissions => $_getList(2);

  @$pb.TagNumber(4)
  $fixnum.Int64 get revision => $_getI64(3);
  @$pb.TagNumber(4)
  set revision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get roomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set roomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomSequence() => $_clearField(5);
}

class GroupMemberRoleChanged extends $pb.GeneratedMessage {
  factory GroupMemberRoleChanged({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? userId,
    RoomMembershipRole? role,
    $fixnum.Int64? membershipRevision,
    $fixnum.Int64? roomSequence,
  }) {
    final result = GroupMemberRoleChanged._();
    if (roomId != null) result.roomId = roomId;
    if (userId != null) result.userId = userId;
    if (role != null) result.role = role;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    return result;
  }

  GroupMemberRoleChanged._();

  factory GroupMemberRoleChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMemberRoleChanged()..mergeFromBuffer(data, registry);
  factory GroupMemberRoleChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMemberRoleChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupMemberRoleChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupMemberRoleChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aE<RoomMembershipRole>(3, _omitFieldNames ? '' : 'role',
        enumValues: RoomMembershipRole.values)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMemberRoleChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMemberRoleChanged copyWith(
          void Function(GroupMemberRoleChanged) updates) =>
      super.copyWith((message) => updates(message as GroupMemberRoleChanged))
          as GroupMemberRoleChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupMemberRoleChanged() / GroupMemberRoleChanged.new instead')
  static GroupMemberRoleChanged create() => GroupMemberRoleChanged._();
  static $pb.GeneratedMessage $_createMessage() => GroupMemberRoleChanged._();
  @$core.override
  GroupMemberRoleChanged createEmptyInstance() => GroupMemberRoleChanged._();
  @$core.pragma('dart2js:noInline')
  static GroupMemberRoleChanged getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupMemberRoleChanged>(
          GroupMemberRoleChanged.$_createMessage);
  static GroupMemberRoleChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get userId => $_getN(1);
  @$pb.TagNumber(2)
  set userId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  RoomMembershipRole get role => $_getN(2);
  @$pb.TagNumber(3)
  set role(RoomMembershipRole value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRole() => $_has(2);
  @$pb.TagNumber(3)
  void clearRole() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get membershipRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMembershipRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMembershipRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get roomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set roomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomSequence() => $_clearField(5);
}

class Acknowledged extends $pb.GeneratedMessage {
  factory Acknowledged() => Acknowledged._();

  Acknowledged._();

  factory Acknowledged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Acknowledged()..mergeFromBuffer(data, registry);
  factory Acknowledged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Acknowledged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Acknowledged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: Acknowledged.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Acknowledged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Acknowledged copyWith(void Function(Acknowledged) updates) =>
      super.copyWith((message) => updates(message as Acknowledged))
          as Acknowledged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Acknowledged() / Acknowledged.new instead')
  static Acknowledged create() => Acknowledged._();
  static $pb.GeneratedMessage $_createMessage() => Acknowledged._();
  @$core.override
  Acknowledged createEmptyInstance() => Acknowledged._();
  @$core.pragma('dart2js:noInline')
  static Acknowledged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Acknowledged>(
          Acknowledged.$_createMessage);
  static Acknowledged? _defaultInstance;
}

class ClientHello extends $pb.GeneratedMessage {
  factory ClientHello({
    $core.Iterable<$core.int>? supportedProtocolVersions,
    $core.Iterable<$core.String>? supportedCapabilityProfiles,
    $core.List<$core.int>? deviceId,
    $core.Iterable<FrameCompression>? supportedFrameCompressions,
    $core.bool? supportsAuthorPresentationDelta,
    $core.bool? supportsMessageSendOperations,
  }) {
    final result = ClientHello._();
    if (supportedProtocolVersions != null)
      result.supportedProtocolVersions.addAll(supportedProtocolVersions);
    if (supportedCapabilityProfiles != null)
      result.supportedCapabilityProfiles.addAll(supportedCapabilityProfiles);
    if (deviceId != null) result.deviceId = deviceId;
    if (supportedFrameCompressions != null)
      result.supportedFrameCompressions.addAll(supportedFrameCompressions);
    if (supportsAuthorPresentationDelta != null)
      result.supportsAuthorPresentationDelta = supportsAuthorPresentationDelta;
    if (supportsMessageSendOperations != null)
      result.supportsMessageSendOperations = supportsMessageSendOperations;
    return result;
  }

  ClientHello._();

  factory ClientHello.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClientHello()..mergeFromBuffer(data, registry);
  factory ClientHello.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClientHello()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClientHello',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ClientHello.$_createMessage)
    ..p<$core.int>(1, _omitFieldNames ? '' : 'supportedProtocolVersions',
        $pb.PbFieldType.KU3)
    ..pPS(2, _omitFieldNames ? '' : 'supportedCapabilityProfiles')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'deviceId', $pb.PbFieldType.OY)
    ..pc<FrameCompression>(4,
        _omitFieldNames ? '' : 'supportedFrameCompressions', $pb.PbFieldType.KE,
        valueOf: FrameCompression.valueOf,
        enumValues: FrameCompression.values,
        defaultEnumValue: FrameCompression.FRAME_COMPRESSION_UNSPECIFIED)
    ..aOB(5, _omitFieldNames ? '' : 'supportsAuthorPresentationDelta')
    ..aOB(6, _omitFieldNames ? '' : 'supportsMessageSendOperations')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClientHello clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClientHello copyWith(void Function(ClientHello) updates) =>
      super.copyWith((message) => updates(message as ClientHello))
          as ClientHello;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ClientHello() / ClientHello.new instead')
  static ClientHello create() => ClientHello._();
  static $pb.GeneratedMessage $_createMessage() => ClientHello._();
  @$core.override
  ClientHello createEmptyInstance() => ClientHello._();
  @$core.pragma('dart2js:noInline')
  static ClientHello getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ClientHello>(
          ClientHello.$_createMessage);
  static ClientHello? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.int> get supportedProtocolVersions => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get supportedCapabilityProfiles => $_getList(1);

  @$pb.TagNumber(3)
  $core.List<$core.int> get deviceId => $_getN(2);
  @$pb.TagNumber(3)
  set deviceId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDeviceId() => $_has(2);
  @$pb.TagNumber(3)
  void clearDeviceId() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<FrameCompression> get supportedFrameCompressions => $_getList(3);

  @$pb.TagNumber(5)
  $core.bool get supportsAuthorPresentationDelta => $_getBF(4);
  @$pb.TagNumber(5)
  set supportsAuthorPresentationDelta($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSupportsAuthorPresentationDelta() => $_has(4);
  @$pb.TagNumber(5)
  void clearSupportsAuthorPresentationDelta() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get supportsMessageSendOperations => $_getBF(5);
  @$pb.TagNumber(6)
  set supportsMessageSendOperations($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSupportsMessageSendOperations() => $_has(5);
  @$pb.TagNumber(6)
  void clearSupportsMessageSendOperations() => $_clearField(6);
}

class ServerHello extends $pb.GeneratedMessage {
  factory ServerHello({
    $core.int? selectedProtocolVersion,
    $core.String? selectedCapabilityProfile,
    $fixnum.Int64? serverTimeMs,
    FrameCompression? selectedFrameCompression,
    $core.List<$core.int>? authorPresentationStreamId,
    $core.bool? supportsMessageSendOperations,
    $core.int? maximumMessageSendPayloadBytes,
  }) {
    final result = ServerHello._();
    if (selectedProtocolVersion != null)
      result.selectedProtocolVersion = selectedProtocolVersion;
    if (selectedCapabilityProfile != null)
      result.selectedCapabilityProfile = selectedCapabilityProfile;
    if (serverTimeMs != null) result.serverTimeMs = serverTimeMs;
    if (selectedFrameCompression != null)
      result.selectedFrameCompression = selectedFrameCompression;
    if (authorPresentationStreamId != null)
      result.authorPresentationStreamId = authorPresentationStreamId;
    if (supportsMessageSendOperations != null)
      result.supportsMessageSendOperations = supportsMessageSendOperations;
    if (maximumMessageSendPayloadBytes != null)
      result.maximumMessageSendPayloadBytes = maximumMessageSendPayloadBytes;
    return result;
  }

  ServerHello._();

  factory ServerHello.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ServerHello()..mergeFromBuffer(data, registry);
  factory ServerHello.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ServerHello()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ServerHello',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ServerHello.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'selectedProtocolVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'selectedCapabilityProfile')
    ..aInt64(3, _omitFieldNames ? '' : 'serverTimeMs')
    ..aE<FrameCompression>(4, _omitFieldNames ? '' : 'selectedFrameCompression',
        enumValues: FrameCompression.values)
    ..a<$core.List<$core.int>>(5,
        _omitFieldNames ? '' : 'authorPresentationStreamId', $pb.PbFieldType.OY)
    ..aOB(6, _omitFieldNames ? '' : 'supportsMessageSendOperations')
    ..aI(7, _omitFieldNames ? '' : 'maximumMessageSendPayloadBytes',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ServerHello clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ServerHello copyWith(void Function(ServerHello) updates) =>
      super.copyWith((message) => updates(message as ServerHello))
          as ServerHello;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ServerHello() / ServerHello.new instead')
  static ServerHello create() => ServerHello._();
  static $pb.GeneratedMessage $_createMessage() => ServerHello._();
  @$core.override
  ServerHello createEmptyInstance() => ServerHello._();
  @$core.pragma('dart2js:noInline')
  static ServerHello getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ServerHello>(
          ServerHello.$_createMessage);
  static ServerHello? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get selectedProtocolVersion => $_getIZ(0);
  @$pb.TagNumber(1)
  set selectedProtocolVersion($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSelectedProtocolVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearSelectedProtocolVersion() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get selectedCapabilityProfile => $_getSZ(1);
  @$pb.TagNumber(2)
  set selectedCapabilityProfile($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSelectedCapabilityProfile() => $_has(1);
  @$pb.TagNumber(2)
  void clearSelectedCapabilityProfile() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get serverTimeMs => $_getI64(2);
  @$pb.TagNumber(3)
  set serverTimeMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasServerTimeMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearServerTimeMs() => $_clearField(3);

  @$pb.TagNumber(4)
  FrameCompression get selectedFrameCompression => $_getN(3);
  @$pb.TagNumber(4)
  set selectedFrameCompression(FrameCompression value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasSelectedFrameCompression() => $_has(3);
  @$pb.TagNumber(4)
  void clearSelectedFrameCompression() => $_clearField(4);

  /// Empty (0 bytes) unless explicitly negotiated; 16-byte UUID when negotiated.
  @$pb.TagNumber(5)
  $core.List<$core.int> get authorPresentationStreamId => $_getN(4);
  @$pb.TagNumber(5)
  set authorPresentationStreamId($core.List<$core.int> value) =>
      $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAuthorPresentationStreamId() => $_has(4);
  @$pb.TagNumber(5)
  void clearAuthorPresentationStreamId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get supportsMessageSendOperations => $_getBF(5);
  @$pb.TagNumber(6)
  set supportsMessageSendOperations($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSupportsMessageSendOperations() => $_has(5);
  @$pb.TagNumber(6)
  void clearSupportsMessageSendOperations() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get maximumMessageSendPayloadBytes => $_getIZ(6);
  @$pb.TagNumber(7)
  set maximumMessageSendPayloadBytes($core.int value) =>
      $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMaximumMessageSendPayloadBytes() => $_has(6);
  @$pb.TagNumber(7)
  void clearMaximumMessageSendPayloadBytes() => $_clearField(7);
}

class Authenticate extends $pb.GeneratedMessage {
  factory Authenticate({
    $core.String? accessToken,
    $core.List<$core.int>? deviceId,
    $core.bool? presencePublicationSuppressed,
  }) {
    final result = Authenticate._();
    if (accessToken != null) result.accessToken = accessToken;
    if (deviceId != null) result.deviceId = deviceId;
    if (presencePublicationSuppressed != null)
      result.presencePublicationSuppressed = presencePublicationSuppressed;
    return result;
  }

  Authenticate._();

  factory Authenticate.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Authenticate()..mergeFromBuffer(data, registry);
  factory Authenticate.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Authenticate()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Authenticate',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: Authenticate.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'accessToken')
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'deviceId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'presencePublicationSuppressed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Authenticate clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Authenticate copyWith(void Function(Authenticate) updates) =>
      super.copyWith((message) => updates(message as Authenticate))
          as Authenticate;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Authenticate() / Authenticate.new instead')
  static Authenticate create() => Authenticate._();
  static $pb.GeneratedMessage $_createMessage() => Authenticate._();
  @$core.override
  Authenticate createEmptyInstance() => Authenticate._();
  @$core.pragma('dart2js:noInline')
  static Authenticate getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Authenticate>(
          Authenticate.$_createMessage);
  static Authenticate? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get accessToken => $_getSZ(0);
  @$pb.TagNumber(1)
  set accessToken($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAccessToken() => $_has(0);
  @$pb.TagNumber(1)
  void clearAccessToken() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get deviceId => $_getN(1);
  @$pb.TagNumber(2)
  set deviceId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get presencePublicationSuppressed => $_getBF(2);
  @$pb.TagNumber(3)
  set presencePublicationSuppressed($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPresencePublicationSuppressed() => $_has(2);
  @$pb.TagNumber(3)
  void clearPresencePublicationSuppressed() => $_clearField(3);
}

class Authenticated extends $pb.GeneratedMessage {
  factory Authenticated({
    $core.List<$core.int>? userId,
    $core.List<$core.int>? deviceId,
    $core.String? selectedCapabilityProfile,
    FrameCompression? selectedFrameCompression,
    $core.List<$core.int>? authorPresentationStreamId,
    $core.bool? supportsMessageSendOperations,
    $core.int? maximumMessageSendPayloadBytes,
  }) {
    final result = Authenticated._();
    if (userId != null) result.userId = userId;
    if (deviceId != null) result.deviceId = deviceId;
    if (selectedCapabilityProfile != null)
      result.selectedCapabilityProfile = selectedCapabilityProfile;
    if (selectedFrameCompression != null)
      result.selectedFrameCompression = selectedFrameCompression;
    if (authorPresentationStreamId != null)
      result.authorPresentationStreamId = authorPresentationStreamId;
    if (supportsMessageSendOperations != null)
      result.supportsMessageSendOperations = supportsMessageSendOperations;
    if (maximumMessageSendPayloadBytes != null)
      result.maximumMessageSendPayloadBytes = maximumMessageSendPayloadBytes;
    return result;
  }

  Authenticated._();

  factory Authenticated.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Authenticated()..mergeFromBuffer(data, registry);
  factory Authenticated.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Authenticated()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Authenticated',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: Authenticated.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'deviceId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'selectedCapabilityProfile')
    ..aE<FrameCompression>(4, _omitFieldNames ? '' : 'selectedFrameCompression',
        enumValues: FrameCompression.values)
    ..a<$core.List<$core.int>>(5,
        _omitFieldNames ? '' : 'authorPresentationStreamId', $pb.PbFieldType.OY)
    ..aOB(6, _omitFieldNames ? '' : 'supportsMessageSendOperations')
    ..aI(7, _omitFieldNames ? '' : 'maximumMessageSendPayloadBytes',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Authenticated clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Authenticated copyWith(void Function(Authenticated) updates) =>
      super.copyWith((message) => updates(message as Authenticated))
          as Authenticated;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Authenticated() / Authenticated.new instead')
  static Authenticated create() => Authenticated._();
  static $pb.GeneratedMessage $_createMessage() => Authenticated._();
  @$core.override
  Authenticated createEmptyInstance() => Authenticated._();
  @$core.pragma('dart2js:noInline')
  static Authenticated getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Authenticated>(
          Authenticated.$_createMessage);
  static Authenticated? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get deviceId => $_getN(1);
  @$pb.TagNumber(2)
  set deviceId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get selectedCapabilityProfile => $_getSZ(2);
  @$pb.TagNumber(3)
  set selectedCapabilityProfile($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSelectedCapabilityProfile() => $_has(2);
  @$pb.TagNumber(3)
  void clearSelectedCapabilityProfile() => $_clearField(3);

  @$pb.TagNumber(4)
  FrameCompression get selectedFrameCompression => $_getN(3);
  @$pb.TagNumber(4)
  set selectedFrameCompression(FrameCompression value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasSelectedFrameCompression() => $_has(3);
  @$pb.TagNumber(4)
  void clearSelectedFrameCompression() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get authorPresentationStreamId => $_getN(4);
  @$pb.TagNumber(5)
  set authorPresentationStreamId($core.List<$core.int> value) =>
      $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAuthorPresentationStreamId() => $_has(4);
  @$pb.TagNumber(5)
  void clearAuthorPresentationStreamId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get supportsMessageSendOperations => $_getBF(5);
  @$pb.TagNumber(6)
  set supportsMessageSendOperations($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSupportsMessageSendOperations() => $_has(5);
  @$pb.TagNumber(6)
  void clearSupportsMessageSendOperations() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get maximumMessageSendPayloadBytes => $_getIZ(6);
  @$pb.TagNumber(7)
  set maximumMessageSendPayloadBytes($core.int value) =>
      $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMaximumMessageSendPayloadBytes() => $_has(6);
  @$pb.TagNumber(7)
  void clearMaximumMessageSendPayloadBytes() => $_clearField(7);
}

class MessageSendOperation extends $pb.GeneratedMessage {
  factory MessageSendOperation({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? senderUserId,
    $core.List<$core.int>? clientMessageId,
    $core.String? text,
    $core.Iterable<$core.List<$core.int>>? mediaIds,
    $core.Iterable<MessageSendMention>? mentions,
    $core.Iterable<MessageSendEntity>? entities,
    $core.List<$core.int>? replyToMessageId,
    $fixnum.Int64? firstSubmissionDeadlineMs,
    $core.int? domainFingerprintVersion,
    $core.List<$core.int>? domainFingerprint,
    $core.int? fingerprintVersion,
    $core.List<$core.int>? fingerprint,
  }) {
    final result = MessageSendOperation._();
    if (roomId != null) result.roomId = roomId;
    if (senderUserId != null) result.senderUserId = senderUserId;
    if (clientMessageId != null) result.clientMessageId = clientMessageId;
    if (text != null) result.text = text;
    if (mediaIds != null) result.mediaIds.addAll(mediaIds);
    if (mentions != null) result.mentions.addAll(mentions);
    if (entities != null) result.entities.addAll(entities);
    if (replyToMessageId != null) result.replyToMessageId = replyToMessageId;
    if (firstSubmissionDeadlineMs != null)
      result.firstSubmissionDeadlineMs = firstSubmissionDeadlineMs;
    if (domainFingerprintVersion != null)
      result.domainFingerprintVersion = domainFingerprintVersion;
    if (domainFingerprint != null) result.domainFingerprint = domainFingerprint;
    if (fingerprintVersion != null)
      result.fingerprintVersion = fingerprintVersion;
    if (fingerprint != null) result.fingerprint = fingerprint;
    return result;
  }

  MessageSendOperation._();

  factory MessageSendOperation.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperation()..mergeFromBuffer(data, registry);
  factory MessageSendOperation.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperation()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperation',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperation.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'senderUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'clientMessageId', $pb.PbFieldType.OY)
    ..aOS(4, _omitFieldNames ? '' : 'text')
    ..p<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'mediaIds', $pb.PbFieldType.PY)
    ..pPM<MessageSendMention>(6, _omitFieldNames ? '' : 'mentions',
        subBuilder: MessageSendMention.$_createMessage)
    ..pPM<MessageSendEntity>(7, _omitFieldNames ? '' : 'entities',
        subBuilder: MessageSendEntity.$_createMessage)
    ..a<$core.List<$core.int>>(
        8, _omitFieldNames ? '' : 'replyToMessageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(9, _omitFieldNames ? '' : 'firstSubmissionDeadlineMs',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(10, _omitFieldNames ? '' : 'domainFingerprintVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        11, _omitFieldNames ? '' : 'domainFingerprint', $pb.PbFieldType.OY)
    ..aI(12, _omitFieldNames ? '' : 'fingerprintVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        13, _omitFieldNames ? '' : 'fingerprint', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperation clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperation copyWith(void Function(MessageSendOperation) updates) =>
      super.copyWith((message) => updates(message as MessageSendOperation))
          as MessageSendOperation;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperation() / MessageSendOperation.new instead')
  static MessageSendOperation create() => MessageSendOperation._();
  static $pb.GeneratedMessage $_createMessage() => MessageSendOperation._();
  @$core.override
  MessageSendOperation createEmptyInstance() => MessageSendOperation._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperation getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperation>(
          MessageSendOperation.$_createMessage);
  static MessageSendOperation? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get senderUserId => $_getN(1);
  @$pb.TagNumber(2)
  set senderUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSenderUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSenderUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get clientMessageId => $_getN(2);
  @$pb.TagNumber(3)
  set clientMessageId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClientMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearClientMessageId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get text => $_getSZ(3);
  @$pb.TagNumber(4)
  set text($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasText() => $_has(3);
  @$pb.TagNumber(4)
  void clearText() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<$core.List<$core.int>> get mediaIds => $_getList(4);

  @$pb.TagNumber(6)
  $pb.PbList<MessageSendMention> get mentions => $_getList(5);

  @$pb.TagNumber(7)
  $pb.PbList<MessageSendEntity> get entities => $_getList(6);

  @$pb.TagNumber(8)
  $core.List<$core.int> get replyToMessageId => $_getN(7);
  @$pb.TagNumber(8)
  set replyToMessageId($core.List<$core.int> value) => $_setBytes(7, value);
  @$pb.TagNumber(8)
  $core.bool hasReplyToMessageId() => $_has(7);
  @$pb.TagNumber(8)
  void clearReplyToMessageId() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get firstSubmissionDeadlineMs => $_getI64(8);
  @$pb.TagNumber(9)
  set firstSubmissionDeadlineMs($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasFirstSubmissionDeadlineMs() => $_has(8);
  @$pb.TagNumber(9)
  void clearFirstSubmissionDeadlineMs() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.int get domainFingerprintVersion => $_getIZ(9);
  @$pb.TagNumber(10)
  set domainFingerprintVersion($core.int value) => $_setUnsignedInt32(9, value);
  @$pb.TagNumber(10)
  $core.bool hasDomainFingerprintVersion() => $_has(9);
  @$pb.TagNumber(10)
  void clearDomainFingerprintVersion() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.List<$core.int> get domainFingerprint => $_getN(10);
  @$pb.TagNumber(11)
  set domainFingerprint($core.List<$core.int> value) => $_setBytes(10, value);
  @$pb.TagNumber(11)
  $core.bool hasDomainFingerprint() => $_has(10);
  @$pb.TagNumber(11)
  void clearDomainFingerprint() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.int get fingerprintVersion => $_getIZ(11);
  @$pb.TagNumber(12)
  set fingerprintVersion($core.int value) => $_setUnsignedInt32(11, value);
  @$pb.TagNumber(12)
  $core.bool hasFingerprintVersion() => $_has(11);
  @$pb.TagNumber(12)
  void clearFingerprintVersion() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.List<$core.int> get fingerprint => $_getN(12);
  @$pb.TagNumber(13)
  set fingerprint($core.List<$core.int> value) => $_setBytes(12, value);
  @$pb.TagNumber(13)
  $core.bool hasFingerprint() => $_has(12);
  @$pb.TagNumber(13)
  void clearFingerprint() => $_clearField(13);
}

enum MessageSendMention_Target { userId, everyone, notSet }

class MessageSendMention extends $pb.GeneratedMessage {
  factory MessageSendMention({
    $core.List<$core.int>? userId,
    $core.bool? everyone,
  }) {
    final result = MessageSendMention._();
    if (userId != null) result.userId = userId;
    if (everyone != null) result.everyone = everyone;
    return result;
  }

  MessageSendMention._();

  factory MessageSendMention.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendMention()..mergeFromBuffer(data, registry);
  factory MessageSendMention.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendMention()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, MessageSendMention_Target>
      _MessageSendMention_TargetByTag = {
    1: MessageSendMention_Target.userId,
    2: MessageSendMention_Target.everyone,
    0: MessageSendMention_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendMention',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendMention.$_createMessage)
    ..oo(0, [1, 2])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'everyone')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendMention clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendMention copyWith(void Function(MessageSendMention) updates) =>
      super.copyWith((message) => updates(message as MessageSendMention))
          as MessageSendMention;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageSendMention() / MessageSendMention.new instead')
  static MessageSendMention create() => MessageSendMention._();
  static $pb.GeneratedMessage $_createMessage() => MessageSendMention._();
  @$core.override
  MessageSendMention createEmptyInstance() => MessageSendMention._();
  @$core.pragma('dart2js:noInline')
  static MessageSendMention getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendMention>(
          MessageSendMention.$_createMessage);
  static MessageSendMention? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  MessageSendMention_Target whichTarget() =>
      _MessageSendMention_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get everyone => $_getBF(1);
  @$pb.TagNumber(2)
  set everyone($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEveryone() => $_has(1);
  @$pb.TagNumber(2)
  void clearEveryone() => $_clearField(2);
}

class MessageSendEntity extends $pb.GeneratedMessage {
  factory MessageSendEntity({
    $core.int? offsetUtf16,
    $core.int? lengthUtf16,
    MessageEntityKind? kind,
    $core.String? linkUrl,
  }) {
    final result = MessageSendEntity._();
    if (offsetUtf16 != null) result.offsetUtf16 = offsetUtf16;
    if (lengthUtf16 != null) result.lengthUtf16 = lengthUtf16;
    if (kind != null) result.kind = kind;
    if (linkUrl != null) result.linkUrl = linkUrl;
    return result;
  }

  MessageSendEntity._();

  factory MessageSendEntity.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendEntity()..mergeFromBuffer(data, registry);
  factory MessageSendEntity.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendEntity()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendEntity',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendEntity.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'offsetUtf16',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'lengthUtf16',
        fieldType: $pb.PbFieldType.OU3)
    ..aE<MessageEntityKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: MessageEntityKind.values)
    ..aOS(4, _omitFieldNames ? '' : 'linkUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendEntity clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendEntity copyWith(void Function(MessageSendEntity) updates) =>
      super.copyWith((message) => updates(message as MessageSendEntity))
          as MessageSendEntity;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageSendEntity() / MessageSendEntity.new instead')
  static MessageSendEntity create() => MessageSendEntity._();
  static $pb.GeneratedMessage $_createMessage() => MessageSendEntity._();
  @$core.override
  MessageSendEntity createEmptyInstance() => MessageSendEntity._();
  @$core.pragma('dart2js:noInline')
  static MessageSendEntity getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageSendEntity>(
          MessageSendEntity.$_createMessage);
  static MessageSendEntity? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get offsetUtf16 => $_getIZ(0);
  @$pb.TagNumber(1)
  set offsetUtf16($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOffsetUtf16() => $_has(0);
  @$pb.TagNumber(1)
  void clearOffsetUtf16() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get lengthUtf16 => $_getIZ(1);
  @$pb.TagNumber(2)
  set lengthUtf16($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLengthUtf16() => $_has(1);
  @$pb.TagNumber(2)
  void clearLengthUtf16() => $_clearField(2);

  @$pb.TagNumber(3)
  MessageEntityKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(MessageEntityKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get linkUrl => $_getSZ(3);
  @$pb.TagNumber(4)
  set linkUrl($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLinkUrl() => $_has(3);
  @$pb.TagNumber(4)
  void clearLinkUrl() => $_clearField(4);
}

class MessageSendOperationIdentity extends $pb.GeneratedMessage {
  factory MessageSendOperationIdentity({
    $core.List<$core.int>? accountId,
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? operationId,
  }) {
    final result = MessageSendOperationIdentity._();
    if (accountId != null) result.accountId = accountId;
    if (roomId != null) result.roomId = roomId;
    if (operationId != null) result.operationId = operationId;
    return result;
  }

  MessageSendOperationIdentity._();

  factory MessageSendOperationIdentity.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationIdentity()..mergeFromBuffer(data, registry);
  factory MessageSendOperationIdentity.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationIdentity()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationIdentity',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationIdentity.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'accountId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'operationId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationIdentity clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationIdentity copyWith(
          void Function(MessageSendOperationIdentity) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationIdentity))
          as MessageSendOperationIdentity;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationIdentity() / MessageSendOperationIdentity.new instead')
  static MessageSendOperationIdentity create() =>
      MessageSendOperationIdentity._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationIdentity._();
  @$core.override
  MessageSendOperationIdentity createEmptyInstance() =>
      MessageSendOperationIdentity._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationIdentity getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationIdentity>(
          MessageSendOperationIdentity.$_createMessage);
  static MessageSendOperationIdentity? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get accountId => $_getN(0);
  @$pb.TagNumber(1)
  set accountId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAccountId() => $_has(0);
  @$pb.TagNumber(1)
  void clearAccountId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get operationId => $_getN(2);
  @$pb.TagNumber(3)
  set operationId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasOperationId() => $_has(2);
  @$pb.TagNumber(3)
  void clearOperationId() => $_clearField(3);
}

class MessageSendOperationFingerprint extends $pb.GeneratedMessage {
  factory MessageSendOperationFingerprint({
    $core.int? version,
    $core.List<$core.int>? digest,
  }) {
    final result = MessageSendOperationFingerprint._();
    if (version != null) result.version = version;
    if (digest != null) result.digest = digest;
    return result;
  }

  MessageSendOperationFingerprint._();

  factory MessageSendOperationFingerprint.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationFingerprint()..mergeFromBuffer(data, registry);
  factory MessageSendOperationFingerprint.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationFingerprint()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationFingerprint',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationFingerprint.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'version', fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'digest', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationFingerprint clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationFingerprint copyWith(
          void Function(MessageSendOperationFingerprint) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationFingerprint))
          as MessageSendOperationFingerprint;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationFingerprint() / MessageSendOperationFingerprint.new instead')
  static MessageSendOperationFingerprint create() =>
      MessageSendOperationFingerprint._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationFingerprint._();
  @$core.override
  MessageSendOperationFingerprint createEmptyInstance() =>
      MessageSendOperationFingerprint._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationFingerprint getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationFingerprint>(
          MessageSendOperationFingerprint.$_createMessage);
  static MessageSendOperationFingerprint? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get version => $_getIZ(0);
  @$pb.TagNumber(1)
  set version($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearVersion() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get digest => $_getN(1);
  @$pb.TagNumber(2)
  set digest($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDigest() => $_has(1);
  @$pb.TagNumber(2)
  void clearDigest() => $_clearField(2);
}

class MessageSendOperationRecover extends $pb.GeneratedMessage {
  factory MessageSendOperationRecover({
    MessageSendOperationIdentity? identity,
    MessageSendOperationFingerprint? fingerprint,
    MessageSendOperationFingerprint? domainFingerprint,
    MessageSendOperationRecover_Action? action,
    $fixnum.Int64? firstSubmissionDeadlineMs,
  }) {
    final result = MessageSendOperationRecover._();
    if (identity != null) result.identity = identity;
    if (fingerprint != null) result.fingerprint = fingerprint;
    if (domainFingerprint != null) result.domainFingerprint = domainFingerprint;
    if (action != null) result.action = action;
    if (firstSubmissionDeadlineMs != null)
      result.firstSubmissionDeadlineMs = firstSubmissionDeadlineMs;
    return result;
  }

  MessageSendOperationRecover._();

  factory MessageSendOperationRecover.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationRecover()..mergeFromBuffer(data, registry);
  factory MessageSendOperationRecover.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationRecover()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationRecover',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationRecover.$_createMessage)
    ..aOM<MessageSendOperationIdentity>(1, _omitFieldNames ? '' : 'identity',
        subBuilder: MessageSendOperationIdentity.$_createMessage)
    ..aOM<MessageSendOperationFingerprint>(
        2, _omitFieldNames ? '' : 'fingerprint',
        subBuilder: MessageSendOperationFingerprint.$_createMessage)
    ..aOM<MessageSendOperationFingerprint>(
        3, _omitFieldNames ? '' : 'domainFingerprint',
        subBuilder: MessageSendOperationFingerprint.$_createMessage)
    ..aE<MessageSendOperationRecover_Action>(5, _omitFieldNames ? '' : 'action',
        enumValues: MessageSendOperationRecover_Action.values)
    ..a<$fixnum.Int64>(6, _omitFieldNames ? '' : 'firstSubmissionDeadlineMs',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationRecover clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationRecover copyWith(
          void Function(MessageSendOperationRecover) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationRecover))
          as MessageSendOperationRecover;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationRecover() / MessageSendOperationRecover.new instead')
  static MessageSendOperationRecover create() =>
      MessageSendOperationRecover._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationRecover._();
  @$core.override
  MessageSendOperationRecover createEmptyInstance() =>
      MessageSendOperationRecover._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationRecover getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationRecover>(
          MessageSendOperationRecover.$_createMessage);
  static MessageSendOperationRecover? _defaultInstance;

  @$pb.TagNumber(1)
  MessageSendOperationIdentity get identity => $_getN(0);
  @$pb.TagNumber(1)
  set identity(MessageSendOperationIdentity value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasIdentity() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdentity() => $_clearField(1);
  @$pb.TagNumber(1)
  MessageSendOperationIdentity ensureIdentity() => $_ensure(0);

  @$pb.TagNumber(2)
  MessageSendOperationFingerprint get fingerprint => $_getN(1);
  @$pb.TagNumber(2)
  set fingerprint(MessageSendOperationFingerprint value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFingerprint() => $_has(1);
  @$pb.TagNumber(2)
  void clearFingerprint() => $_clearField(2);
  @$pb.TagNumber(2)
  MessageSendOperationFingerprint ensureFingerprint() => $_ensure(1);

  @$pb.TagNumber(3)
  MessageSendOperationFingerprint get domainFingerprint => $_getN(2);
  @$pb.TagNumber(3)
  set domainFingerprint(MessageSendOperationFingerprint value) =>
      $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDomainFingerprint() => $_has(2);
  @$pb.TagNumber(3)
  void clearDomainFingerprint() => $_clearField(3);
  @$pb.TagNumber(3)
  MessageSendOperationFingerprint ensureDomainFingerprint() => $_ensure(2);

  @$pb.TagNumber(5)
  MessageSendOperationRecover_Action get action => $_getN(3);
  @$pb.TagNumber(5)
  set action(MessageSendOperationRecover_Action value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasAction() => $_has(3);
  @$pb.TagNumber(5)
  void clearAction() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get firstSubmissionDeadlineMs => $_getI64(4);
  @$pb.TagNumber(6)
  set firstSubmissionDeadlineMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(6)
  $core.bool hasFirstSubmissionDeadlineMs() => $_has(4);
  @$pb.TagNumber(6)
  void clearFirstSubmissionDeadlineMs() => $_clearField(6);
}

class MessageSendOperationAcceptance extends $pb.GeneratedMessage {
  factory MessageSendOperationAcceptance({
    $core.List<$core.int>? messageId,
    $fixnum.Int64? roomSequence,
  }) {
    final result = MessageSendOperationAcceptance._();
    if (messageId != null) result.messageId = messageId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    return result;
  }

  MessageSendOperationAcceptance._();

  factory MessageSendOperationAcceptance.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationAcceptance()..mergeFromBuffer(data, registry);
  factory MessageSendOperationAcceptance.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationAcceptance()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationAcceptance',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationAcceptance.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationAcceptance clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationAcceptance copyWith(
          void Function(MessageSendOperationAcceptance) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationAcceptance))
          as MessageSendOperationAcceptance;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationAcceptance() / MessageSendOperationAcceptance.new instead')
  static MessageSendOperationAcceptance create() =>
      MessageSendOperationAcceptance._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationAcceptance._();
  @$core.override
  MessageSendOperationAcceptance createEmptyInstance() =>
      MessageSendOperationAcceptance._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationAcceptance getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationAcceptance>(
          MessageSendOperationAcceptance.$_createMessage);
  static MessageSendOperationAcceptance? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get messageId => $_getN(0);
  @$pb.TagNumber(1)
  set messageId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessageId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get roomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set roomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomSequence() => $_clearField(2);
}

class MessageSendOperationRejection extends $pb.GeneratedMessage {
  factory MessageSendOperationRejection({
    MessageSendOperationRejection_Reason? reason,
  }) {
    final result = MessageSendOperationRejection._();
    if (reason != null) result.reason = reason;
    return result;
  }

  MessageSendOperationRejection._();

  factory MessageSendOperationRejection.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationRejection()..mergeFromBuffer(data, registry);
  factory MessageSendOperationRejection.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationRejection()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationRejection',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationRejection.$_createMessage)
    ..aE<MessageSendOperationRejection_Reason>(
        1, _omitFieldNames ? '' : 'reason',
        enumValues: MessageSendOperationRejection_Reason.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationRejection clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationRejection copyWith(
          void Function(MessageSendOperationRejection) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationRejection))
          as MessageSendOperationRejection;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationRejection() / MessageSendOperationRejection.new instead')
  static MessageSendOperationRejection create() =>
      MessageSendOperationRejection._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationRejection._();
  @$core.override
  MessageSendOperationRejection createEmptyInstance() =>
      MessageSendOperationRejection._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationRejection getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationRejection>(
          MessageSendOperationRejection.$_createMessage);
  static MessageSendOperationRejection? _defaultInstance;

  @$pb.TagNumber(1)
  MessageSendOperationRejection_Reason get reason => $_getN(0);
  @$pb.TagNumber(1)
  set reason(MessageSendOperationRejection_Reason value) =>
      $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasReason() => $_has(0);
  @$pb.TagNumber(1)
  void clearReason() => $_clearField(1);
}

enum MessageSendOperationReceipt_Outcome { accepted, rejected, notSet }

class MessageSendOperationReceipt extends $pb.GeneratedMessage {
  factory MessageSendOperationReceipt({
    MessageSendOperationIdentity? identity,
    MessageSendOperationFingerprint? fingerprint,
    $fixnum.Int64? resolvedAtMs,
    MessageSendOperationAcceptance? accepted,
    MessageSendOperationRejection? rejected,
  }) {
    final result = MessageSendOperationReceipt._();
    if (identity != null) result.identity = identity;
    if (fingerprint != null) result.fingerprint = fingerprint;
    if (resolvedAtMs != null) result.resolvedAtMs = resolvedAtMs;
    if (accepted != null) result.accepted = accepted;
    if (rejected != null) result.rejected = rejected;
    return result;
  }

  MessageSendOperationReceipt._();

  factory MessageSendOperationReceipt.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationReceipt()..mergeFromBuffer(data, registry);
  factory MessageSendOperationReceipt.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationReceipt()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, MessageSendOperationReceipt_Outcome>
      _MessageSendOperationReceipt_OutcomeByTag = {
    4: MessageSendOperationReceipt_Outcome.accepted,
    5: MessageSendOperationReceipt_Outcome.rejected,
    0: MessageSendOperationReceipt_Outcome.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationReceipt',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationReceipt.$_createMessage)
    ..oo(0, [4, 5])
    ..aOM<MessageSendOperationIdentity>(1, _omitFieldNames ? '' : 'identity',
        subBuilder: MessageSendOperationIdentity.$_createMessage)
    ..aOM<MessageSendOperationFingerprint>(
        2, _omitFieldNames ? '' : 'fingerprint',
        subBuilder: MessageSendOperationFingerprint.$_createMessage)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'resolvedAtMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<MessageSendOperationAcceptance>(4, _omitFieldNames ? '' : 'accepted',
        subBuilder: MessageSendOperationAcceptance.$_createMessage)
    ..aOM<MessageSendOperationRejection>(5, _omitFieldNames ? '' : 'rejected',
        subBuilder: MessageSendOperationRejection.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationReceipt clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationReceipt copyWith(
          void Function(MessageSendOperationReceipt) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationReceipt))
          as MessageSendOperationReceipt;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationReceipt() / MessageSendOperationReceipt.new instead')
  static MessageSendOperationReceipt create() =>
      MessageSendOperationReceipt._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationReceipt._();
  @$core.override
  MessageSendOperationReceipt createEmptyInstance() =>
      MessageSendOperationReceipt._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationReceipt getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationReceipt>(
          MessageSendOperationReceipt.$_createMessage);
  static MessageSendOperationReceipt? _defaultInstance;

  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  MessageSendOperationReceipt_Outcome whichOutcome() =>
      _MessageSendOperationReceipt_OutcomeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  void clearOutcome() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  MessageSendOperationIdentity get identity => $_getN(0);
  @$pb.TagNumber(1)
  set identity(MessageSendOperationIdentity value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasIdentity() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdentity() => $_clearField(1);
  @$pb.TagNumber(1)
  MessageSendOperationIdentity ensureIdentity() => $_ensure(0);

  @$pb.TagNumber(2)
  MessageSendOperationFingerprint get fingerprint => $_getN(1);
  @$pb.TagNumber(2)
  set fingerprint(MessageSendOperationFingerprint value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFingerprint() => $_has(1);
  @$pb.TagNumber(2)
  void clearFingerprint() => $_clearField(2);
  @$pb.TagNumber(2)
  MessageSendOperationFingerprint ensureFingerprint() => $_ensure(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get resolvedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set resolvedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasResolvedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearResolvedAtMs() => $_clearField(3);

  @$pb.TagNumber(4)
  MessageSendOperationAcceptance get accepted => $_getN(3);
  @$pb.TagNumber(4)
  set accepted(MessageSendOperationAcceptance value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasAccepted() => $_has(3);
  @$pb.TagNumber(4)
  void clearAccepted() => $_clearField(4);
  @$pb.TagNumber(4)
  MessageSendOperationAcceptance ensureAccepted() => $_ensure(3);

  @$pb.TagNumber(5)
  MessageSendOperationRejection get rejected => $_getN(4);
  @$pb.TagNumber(5)
  set rejected(MessageSendOperationRejection value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasRejected() => $_has(4);
  @$pb.TagNumber(5)
  void clearRejected() => $_clearField(5);
  @$pb.TagNumber(5)
  MessageSendOperationRejection ensureRejected() => $_ensure(4);
}

class MessageSendOperationRetryHint extends $pb.GeneratedMessage {
  factory MessageSendOperationRetryHint({
    MessageSendOperationIdentity? identity,
    MessageSendOperationFingerprint? fingerprint,
    MessageSendOperationRetryHint_Reason? reason,
    $fixnum.Int64? retryAfterMs,
  }) {
    final result = MessageSendOperationRetryHint._();
    if (identity != null) result.identity = identity;
    if (fingerprint != null) result.fingerprint = fingerprint;
    if (reason != null) result.reason = reason;
    if (retryAfterMs != null) result.retryAfterMs = retryAfterMs;
    return result;
  }

  MessageSendOperationRetryHint._();

  factory MessageSendOperationRetryHint.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationRetryHint()..mergeFromBuffer(data, registry);
  factory MessageSendOperationRetryHint.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationRetryHint()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationRetryHint',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationRetryHint.$_createMessage)
    ..aOM<MessageSendOperationIdentity>(1, _omitFieldNames ? '' : 'identity',
        subBuilder: MessageSendOperationIdentity.$_createMessage)
    ..aOM<MessageSendOperationFingerprint>(
        2, _omitFieldNames ? '' : 'fingerprint',
        subBuilder: MessageSendOperationFingerprint.$_createMessage)
    ..aE<MessageSendOperationRetryHint_Reason>(
        3, _omitFieldNames ? '' : 'reason',
        enumValues: MessageSendOperationRetryHint_Reason.values)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'retryAfterMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationRetryHint clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationRetryHint copyWith(
          void Function(MessageSendOperationRetryHint) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationRetryHint))
          as MessageSendOperationRetryHint;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationRetryHint() / MessageSendOperationRetryHint.new instead')
  static MessageSendOperationRetryHint create() =>
      MessageSendOperationRetryHint._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationRetryHint._();
  @$core.override
  MessageSendOperationRetryHint createEmptyInstance() =>
      MessageSendOperationRetryHint._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationRetryHint getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationRetryHint>(
          MessageSendOperationRetryHint.$_createMessage);
  static MessageSendOperationRetryHint? _defaultInstance;

  @$pb.TagNumber(1)
  MessageSendOperationIdentity get identity => $_getN(0);
  @$pb.TagNumber(1)
  set identity(MessageSendOperationIdentity value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasIdentity() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdentity() => $_clearField(1);
  @$pb.TagNumber(1)
  MessageSendOperationIdentity ensureIdentity() => $_ensure(0);

  @$pb.TagNumber(2)
  MessageSendOperationFingerprint get fingerprint => $_getN(1);
  @$pb.TagNumber(2)
  set fingerprint(MessageSendOperationFingerprint value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFingerprint() => $_has(1);
  @$pb.TagNumber(2)
  void clearFingerprint() => $_clearField(2);
  @$pb.TagNumber(2)
  MessageSendOperationFingerprint ensureFingerprint() => $_ensure(1);

  @$pb.TagNumber(3)
  MessageSendOperationRetryHint_Reason get reason => $_getN(2);
  @$pb.TagNumber(3)
  set reason(MessageSendOperationRetryHint_Reason value) =>
      $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasReason() => $_has(2);
  @$pb.TagNumber(3)
  void clearReason() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get retryAfterMs => $_getI64(3);
  @$pb.TagNumber(4)
  set retryAfterMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRetryAfterMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearRetryAfterMs() => $_clearField(4);
}

enum MessageSendOperationResult_Result {
  deferred,
  receipt,
  unresolved,
  fingerprintConflict,
  notSet
}

class MessageSendOperationResult extends $pb.GeneratedMessage {
  factory MessageSendOperationResult({
    MessageSendOperationRetryHint? deferred,
    MessageSendOperationReceipt? receipt,
    $core.bool? unresolved,
    $core.bool? fingerprintConflict,
  }) {
    final result = MessageSendOperationResult._();
    if (deferred != null) result.deferred = deferred;
    if (receipt != null) result.receipt = receipt;
    if (unresolved != null) result.unresolved = unresolved;
    if (fingerprintConflict != null)
      result.fingerprintConflict = fingerprintConflict;
    return result;
  }

  MessageSendOperationResult._();

  factory MessageSendOperationResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationResult()..mergeFromBuffer(data, registry);
  factory MessageSendOperationResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSendOperationResult()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, MessageSendOperationResult_Result>
      _MessageSendOperationResult_ResultByTag = {
    1: MessageSendOperationResult_Result.deferred,
    2: MessageSendOperationResult_Result.receipt,
    3: MessageSendOperationResult_Result.unresolved,
    4: MessageSendOperationResult_Result.fingerprintConflict,
    0: MessageSendOperationResult_Result.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSendOperationResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageSendOperationResult.$_createMessage)
    ..oo(0, [1, 2, 3, 4])
    ..aOM<MessageSendOperationRetryHint>(1, _omitFieldNames ? '' : 'deferred',
        subBuilder: MessageSendOperationRetryHint.$_createMessage)
    ..aOM<MessageSendOperationReceipt>(2, _omitFieldNames ? '' : 'receipt',
        subBuilder: MessageSendOperationReceipt.$_createMessage)
    ..aOB(3, _omitFieldNames ? '' : 'unresolved')
    ..aOB(4, _omitFieldNames ? '' : 'fingerprintConflict')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSendOperationResult copyWith(
          void Function(MessageSendOperationResult) updates) =>
      super.copyWith(
              (message) => updates(message as MessageSendOperationResult))
          as MessageSendOperationResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MessageSendOperationResult() / MessageSendOperationResult.new instead')
  static MessageSendOperationResult create() => MessageSendOperationResult._();
  static $pb.GeneratedMessage $_createMessage() =>
      MessageSendOperationResult._();
  @$core.override
  MessageSendOperationResult createEmptyInstance() =>
      MessageSendOperationResult._();
  @$core.pragma('dart2js:noInline')
  static MessageSendOperationResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessageSendOperationResult>(
          MessageSendOperationResult.$_createMessage);
  static MessageSendOperationResult? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  MessageSendOperationResult_Result whichResult() =>
      _MessageSendOperationResult_ResultByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  void clearResult() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  MessageSendOperationRetryHint get deferred => $_getN(0);
  @$pb.TagNumber(1)
  set deferred(MessageSendOperationRetryHint value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasDeferred() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeferred() => $_clearField(1);
  @$pb.TagNumber(1)
  MessageSendOperationRetryHint ensureDeferred() => $_ensure(0);

  @$pb.TagNumber(2)
  MessageSendOperationReceipt get receipt => $_getN(1);
  @$pb.TagNumber(2)
  set receipt(MessageSendOperationReceipt value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasReceipt() => $_has(1);
  @$pb.TagNumber(2)
  void clearReceipt() => $_clearField(2);
  @$pb.TagNumber(2)
  MessageSendOperationReceipt ensureReceipt() => $_ensure(1);

  @$pb.TagNumber(3)
  $core.bool get unresolved => $_getBF(2);
  @$pb.TagNumber(3)
  set unresolved($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUnresolved() => $_has(2);
  @$pb.TagNumber(3)
  void clearUnresolved() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get fingerprintConflict => $_getBF(3);
  @$pb.TagNumber(4)
  set fingerprintConflict($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFingerprintConflict() => $_has(3);
  @$pb.TagNumber(4)
  void clearFingerprintConflict() => $_clearField(4);
}

class Heartbeat extends $pb.GeneratedMessage {
  factory Heartbeat({
    $fixnum.Int64? clientTimeMs,
    $core.Iterable<GroupEventProgress>? roomProgress,
  }) {
    final result = Heartbeat._();
    if (clientTimeMs != null) result.clientTimeMs = clientTimeMs;
    if (roomProgress != null) result.roomProgress.addAll(roomProgress);
    return result;
  }

  Heartbeat._();

  factory Heartbeat.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Heartbeat()..mergeFromBuffer(data, registry);
  factory Heartbeat.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Heartbeat()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Heartbeat',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: Heartbeat.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'clientTimeMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<GroupEventProgress>(2, _omitFieldNames ? '' : 'roomProgress',
        subBuilder: GroupEventProgress.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Heartbeat clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Heartbeat copyWith(void Function(Heartbeat) updates) =>
      super.copyWith((message) => updates(message as Heartbeat)) as Heartbeat;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Heartbeat() / Heartbeat.new instead')
  static Heartbeat create() => Heartbeat._();
  static $pb.GeneratedMessage $_createMessage() => Heartbeat._();
  @$core.override
  Heartbeat createEmptyInstance() => Heartbeat._();
  @$core.pragma('dart2js:noInline')
  static Heartbeat getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Heartbeat>(Heartbeat.$_createMessage);
  static Heartbeat? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get clientTimeMs => $_getI64(0);
  @$pb.TagNumber(1)
  set clientTimeMs($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasClientTimeMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearClientTimeMs() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<GroupEventProgress> get roomProgress => $_getList(1);
}

class HeartbeatAck extends $pb.GeneratedMessage {
  factory HeartbeatAck({
    $fixnum.Int64? serverTimeMs,
    $core.Iterable<GroupEventProgressState>? roomSubscriptionStates,
  }) {
    final result = HeartbeatAck._();
    if (serverTimeMs != null) result.serverTimeMs = serverTimeMs;
    if (roomSubscriptionStates != null)
      result.roomSubscriptionStates.addAll(roomSubscriptionStates);
    return result;
  }

  HeartbeatAck._();

  factory HeartbeatAck.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      HeartbeatAck()..mergeFromBuffer(data, registry);
  factory HeartbeatAck.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      HeartbeatAck()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'HeartbeatAck',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: HeartbeatAck.$_createMessage)
    ..aInt64(1, _omitFieldNames ? '' : 'serverTimeMs')
    ..pPM<GroupEventProgressState>(
        2, _omitFieldNames ? '' : 'roomSubscriptionStates',
        subBuilder: GroupEventProgressState.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  HeartbeatAck clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  HeartbeatAck copyWith(void Function(HeartbeatAck) updates) =>
      super.copyWith((message) => updates(message as HeartbeatAck))
          as HeartbeatAck;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use HeartbeatAck() / HeartbeatAck.new instead')
  static HeartbeatAck create() => HeartbeatAck._();
  static $pb.GeneratedMessage $_createMessage() => HeartbeatAck._();
  @$core.override
  HeartbeatAck createEmptyInstance() => HeartbeatAck._();
  @$core.pragma('dart2js:noInline')
  static HeartbeatAck getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HeartbeatAck>(
          HeartbeatAck.$_createMessage);
  static HeartbeatAck? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get serverTimeMs => $_getI64(0);
  @$pb.TagNumber(1)
  set serverTimeMs($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasServerTimeMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearServerTimeMs() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<GroupEventProgressState> get roomSubscriptionStates =>
      $_getList(1);
}

class GroupEventProgress extends $pb.GeneratedMessage {
  factory GroupEventProgress({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? scopeGeneration,
    $fixnum.Int64? appliedRoomSequence,
  }) {
    final result = GroupEventProgress._();
    if (roomId != null) result.roomId = roomId;
    if (scopeGeneration != null) result.scopeGeneration = scopeGeneration;
    if (appliedRoomSequence != null)
      result.appliedRoomSequence = appliedRoomSequence;
    return result;
  }

  GroupEventProgress._();

  factory GroupEventProgress.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventProgress()..mergeFromBuffer(data, registry);
  factory GroupEventProgress.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventProgress()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventProgress',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventProgress.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'scopeGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'appliedRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventProgress clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventProgress copyWith(void Function(GroupEventProgress) updates) =>
      super.copyWith((message) => updates(message as GroupEventProgress))
          as GroupEventProgress;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupEventProgress() / GroupEventProgress.new instead')
  static GroupEventProgress create() => GroupEventProgress._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventProgress._();
  @$core.override
  GroupEventProgress createEmptyInstance() => GroupEventProgress._();
  @$core.pragma('dart2js:noInline')
  static GroupEventProgress getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventProgress>(
          GroupEventProgress.$_createMessage);
  static GroupEventProgress? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get scopeGeneration => $_getI64(1);
  @$pb.TagNumber(2)
  set scopeGeneration($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasScopeGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearScopeGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get appliedRoomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set appliedRoomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAppliedRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearAppliedRoomSequence() => $_clearField(3);
}

class DeviceRoomCursor extends $pb.GeneratedMessage {
  factory DeviceRoomCursor({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? appliedThrough,
  }) {
    final result = DeviceRoomCursor._();
    if (roomId != null) result.roomId = roomId;
    if (appliedThrough != null) result.appliedThrough = appliedThrough;
    return result;
  }

  DeviceRoomCursor._();

  factory DeviceRoomCursor.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceRoomCursor()..mergeFromBuffer(data, registry);
  factory DeviceRoomCursor.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceRoomCursor()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeviceRoomCursor',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: DeviceRoomCursor.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'appliedThrough', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceRoomCursor clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceRoomCursor copyWith(void Function(DeviceRoomCursor) updates) =>
      super.copyWith((message) => updates(message as DeviceRoomCursor))
          as DeviceRoomCursor;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeviceRoomCursor() / DeviceRoomCursor.new instead')
  static DeviceRoomCursor create() => DeviceRoomCursor._();
  static $pb.GeneratedMessage $_createMessage() => DeviceRoomCursor._();
  @$core.override
  DeviceRoomCursor createEmptyInstance() => DeviceRoomCursor._();
  @$core.pragma('dart2js:noInline')
  static DeviceRoomCursor getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DeviceRoomCursor>(
          DeviceRoomCursor.$_createMessage);
  static DeviceRoomCursor? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get appliedThrough => $_getI64(1);
  @$pb.TagNumber(2)
  set appliedThrough($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAppliedThrough() => $_has(1);
  @$pb.TagNumber(2)
  void clearAppliedThrough() => $_clearField(2);
}

class DeviceRoomProgressReport extends $pb.GeneratedMessage {
  factory DeviceRoomProgressReport({
    $core.Iterable<DeviceRoomCursor>? rooms,
  }) {
    final result = DeviceRoomProgressReport._();
    if (rooms != null) result.rooms.addAll(rooms);
    return result;
  }

  DeviceRoomProgressReport._();

  factory DeviceRoomProgressReport.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceRoomProgressReport()..mergeFromBuffer(data, registry);
  factory DeviceRoomProgressReport.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceRoomProgressReport()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeviceRoomProgressReport',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: DeviceRoomProgressReport.$_createMessage)
    ..pPM<DeviceRoomCursor>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: DeviceRoomCursor.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceRoomProgressReport clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceRoomProgressReport copyWith(
          void Function(DeviceRoomProgressReport) updates) =>
      super.copyWith((message) => updates(message as DeviceRoomProgressReport))
          as DeviceRoomProgressReport;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeviceRoomProgressReport() / DeviceRoomProgressReport.new instead')
  static DeviceRoomProgressReport create() => DeviceRoomProgressReport._();
  static $pb.GeneratedMessage $_createMessage() => DeviceRoomProgressReport._();
  @$core.override
  DeviceRoomProgressReport createEmptyInstance() =>
      DeviceRoomProgressReport._();
  @$core.pragma('dart2js:noInline')
  static DeviceRoomProgressReport getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeviceRoomProgressReport>(
          DeviceRoomProgressReport.$_createMessage);
  static DeviceRoomProgressReport? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<DeviceRoomCursor> get rooms => $_getList(0);
}

class DeviceRoomProgressRecorded extends $pb.GeneratedMessage {
  factory DeviceRoomProgressRecorded({
    $core.Iterable<DeviceRoomCursor>? rooms,
  }) {
    final result = DeviceRoomProgressRecorded._();
    if (rooms != null) result.rooms.addAll(rooms);
    return result;
  }

  DeviceRoomProgressRecorded._();

  factory DeviceRoomProgressRecorded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceRoomProgressRecorded()..mergeFromBuffer(data, registry);
  factory DeviceRoomProgressRecorded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceRoomProgressRecorded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeviceRoomProgressRecorded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: DeviceRoomProgressRecorded.$_createMessage)
    ..pPM<DeviceRoomCursor>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: DeviceRoomCursor.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceRoomProgressRecorded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceRoomProgressRecorded copyWith(
          void Function(DeviceRoomProgressRecorded) updates) =>
      super.copyWith(
              (message) => updates(message as DeviceRoomProgressRecorded))
          as DeviceRoomProgressRecorded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeviceRoomProgressRecorded() / DeviceRoomProgressRecorded.new instead')
  static DeviceRoomProgressRecorded create() => DeviceRoomProgressRecorded._();
  static $pb.GeneratedMessage $_createMessage() =>
      DeviceRoomProgressRecorded._();
  @$core.override
  DeviceRoomProgressRecorded createEmptyInstance() =>
      DeviceRoomProgressRecorded._();
  @$core.pragma('dart2js:noInline')
  static DeviceRoomProgressRecorded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeviceRoomProgressRecorded>(
          DeviceRoomProgressRecorded.$_createMessage);
  static DeviceRoomProgressRecorded? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<DeviceRoomCursor> get rooms => $_getList(0);
}

class GroupEventProgressState extends $pb.GeneratedMessage {
  factory GroupEventProgressState({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? scopeGeneration,
    $fixnum.Int64? highWatermark,
    $fixnum.Int64? appliedRoomSequence,
    $core.bool? ready,
  }) {
    final result = GroupEventProgressState._();
    if (roomId != null) result.roomId = roomId;
    if (scopeGeneration != null) result.scopeGeneration = scopeGeneration;
    if (highWatermark != null) result.highWatermark = highWatermark;
    if (appliedRoomSequence != null)
      result.appliedRoomSequence = appliedRoomSequence;
    if (ready != null) result.ready = ready;
    return result;
  }

  GroupEventProgressState._();

  factory GroupEventProgressState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventProgressState()..mergeFromBuffer(data, registry);
  factory GroupEventProgressState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventProgressState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventProgressState',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventProgressState.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'scopeGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'highWatermark', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'appliedRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(5, _omitFieldNames ? '' : 'ready')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventProgressState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventProgressState copyWith(
          void Function(GroupEventProgressState) updates) =>
      super.copyWith((message) => updates(message as GroupEventProgressState))
          as GroupEventProgressState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupEventProgressState() / GroupEventProgressState.new instead')
  static GroupEventProgressState create() => GroupEventProgressState._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventProgressState._();
  @$core.override
  GroupEventProgressState createEmptyInstance() => GroupEventProgressState._();
  @$core.pragma('dart2js:noInline')
  static GroupEventProgressState getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventProgressState>(
          GroupEventProgressState.$_createMessage);
  static GroupEventProgressState? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get scopeGeneration => $_getI64(1);
  @$pb.TagNumber(2)
  set scopeGeneration($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasScopeGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearScopeGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get highWatermark => $_getI64(2);
  @$pb.TagNumber(3)
  set highWatermark($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHighWatermark() => $_has(2);
  @$pb.TagNumber(3)
  void clearHighWatermark() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get appliedRoomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set appliedRoomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAppliedRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearAppliedRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get ready => $_getBF(4);
  @$pb.TagNumber(5)
  set ready($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasReady() => $_has(4);
  @$pb.TagNumber(5)
  void clearReady() => $_clearField(5);
}

class LiveActivityPreferencesSet extends $pb.GeneratedMessage {
  factory LiveActivityPreferencesSet({
    $core.bool? allowsOnlinePresence,
    $core.bool? allowsTypingIndicators,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = LiveActivityPreferencesSet._();
    if (allowsOnlinePresence != null)
      result.allowsOnlinePresence = allowsOnlinePresence;
    if (allowsTypingIndicators != null)
      result.allowsTypingIndicators = allowsTypingIndicators;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  LiveActivityPreferencesSet._();

  factory LiveActivityPreferencesSet.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveActivityPreferencesSet()..mergeFromBuffer(data, registry);
  factory LiveActivityPreferencesSet.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveActivityPreferencesSet()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LiveActivityPreferencesSet',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: LiveActivityPreferencesSet.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'allowsOnlinePresence')
    ..aOB(2, _omitFieldNames ? '' : 'allowsTypingIndicators')
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveActivityPreferencesSet clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveActivityPreferencesSet copyWith(
          void Function(LiveActivityPreferencesSet) updates) =>
      super.copyWith(
              (message) => updates(message as LiveActivityPreferencesSet))
          as LiveActivityPreferencesSet;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use LiveActivityPreferencesSet() / LiveActivityPreferencesSet.new instead')
  static LiveActivityPreferencesSet create() => LiveActivityPreferencesSet._();
  static $pb.GeneratedMessage $_createMessage() =>
      LiveActivityPreferencesSet._();
  @$core.override
  LiveActivityPreferencesSet createEmptyInstance() =>
      LiveActivityPreferencesSet._();
  @$core.pragma('dart2js:noInline')
  static LiveActivityPreferencesSet getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LiveActivityPreferencesSet>(
          LiveActivityPreferencesSet.$_createMessage);
  static LiveActivityPreferencesSet? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get allowsOnlinePresence => $_getBF(0);
  @$pb.TagNumber(1)
  set allowsOnlinePresence($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAllowsOnlinePresence() => $_has(0);
  @$pb.TagNumber(1)
  void clearAllowsOnlinePresence() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allowsTypingIndicators => $_getBF(1);
  @$pb.TagNumber(2)
  set allowsTypingIndicators($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllowsTypingIndicators() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllowsTypingIndicators() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAtMs() => $_clearField(3);
}

class GetLiveActivityPreferences extends $pb.GeneratedMessage {
  factory GetLiveActivityPreferences() => GetLiveActivityPreferences._();

  GetLiveActivityPreferences._();

  factory GetLiveActivityPreferences.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetLiveActivityPreferences()..mergeFromBuffer(data, registry);
  factory GetLiveActivityPreferences.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetLiveActivityPreferences()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetLiveActivityPreferences',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GetLiveActivityPreferences.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetLiveActivityPreferences clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetLiveActivityPreferences copyWith(
          void Function(GetLiveActivityPreferences) updates) =>
      super.copyWith(
              (message) => updates(message as GetLiveActivityPreferences))
          as GetLiveActivityPreferences;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetLiveActivityPreferences() / GetLiveActivityPreferences.new instead')
  static GetLiveActivityPreferences create() => GetLiveActivityPreferences._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetLiveActivityPreferences._();
  @$core.override
  GetLiveActivityPreferences createEmptyInstance() =>
      GetLiveActivityPreferences._();
  @$core.pragma('dart2js:noInline')
  static GetLiveActivityPreferences getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetLiveActivityPreferences>(
          GetLiveActivityPreferences.$_createMessage);
  static GetLiveActivityPreferences? _defaultInstance;
}

class LiveActivityPreferences extends $pb.GeneratedMessage {
  factory LiveActivityPreferences({
    $core.bool? allowsOnlinePresence,
    $core.bool? allowsTypingIndicators,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = LiveActivityPreferences._();
    if (allowsOnlinePresence != null)
      result.allowsOnlinePresence = allowsOnlinePresence;
    if (allowsTypingIndicators != null)
      result.allowsTypingIndicators = allowsTypingIndicators;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  LiveActivityPreferences._();

  factory LiveActivityPreferences.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveActivityPreferences()..mergeFromBuffer(data, registry);
  factory LiveActivityPreferences.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LiveActivityPreferences()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LiveActivityPreferences',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: LiveActivityPreferences.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'allowsOnlinePresence')
    ..aOB(2, _omitFieldNames ? '' : 'allowsTypingIndicators')
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveActivityPreferences clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LiveActivityPreferences copyWith(
          void Function(LiveActivityPreferences) updates) =>
      super.copyWith((message) => updates(message as LiveActivityPreferences))
          as LiveActivityPreferences;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use LiveActivityPreferences() / LiveActivityPreferences.new instead')
  static LiveActivityPreferences create() => LiveActivityPreferences._();
  static $pb.GeneratedMessage $_createMessage() => LiveActivityPreferences._();
  @$core.override
  LiveActivityPreferences createEmptyInstance() => LiveActivityPreferences._();
  @$core.pragma('dart2js:noInline')
  static LiveActivityPreferences getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LiveActivityPreferences>(
          LiveActivityPreferences.$_createMessage);
  static LiveActivityPreferences? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get allowsOnlinePresence => $_getBF(0);
  @$pb.TagNumber(1)
  set allowsOnlinePresence($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAllowsOnlinePresence() => $_has(0);
  @$pb.TagNumber(1)
  void clearAllowsOnlinePresence() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allowsTypingIndicators => $_getBF(1);
  @$pb.TagNumber(2)
  set allowsTypingIndicators($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllowsTypingIndicators() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllowsTypingIndicators() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAtMs() => $_clearField(3);
}

class SubscribePresence extends $pb.GeneratedMessage {
  factory SubscribePresence({
    $core.List<$core.int>? roomId,
  }) {
    final result = SubscribePresence._();
    if (roomId != null) result.roomId = roomId;
    return result;
  }

  SubscribePresence._();

  factory SubscribePresence.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubscribePresence()..mergeFromBuffer(data, registry);
  factory SubscribePresence.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubscribePresence()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SubscribePresence',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SubscribePresence.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubscribePresence clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubscribePresence copyWith(void Function(SubscribePresence) updates) =>
      super.copyWith((message) => updates(message as SubscribePresence))
          as SubscribePresence;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SubscribePresence() / SubscribePresence.new instead')
  static SubscribePresence create() => SubscribePresence._();
  static $pb.GeneratedMessage $_createMessage() => SubscribePresence._();
  @$core.override
  SubscribePresence createEmptyInstance() => SubscribePresence._();
  @$core.pragma('dart2js:noInline')
  static SubscribePresence getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SubscribePresence>(
          SubscribePresence.$_createMessage);
  static SubscribePresence? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);
}

class PresenceSubscribed extends $pb.GeneratedMessage {
  factory PresenceSubscribed({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    $core.bool? isOnline,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = PresenceSubscribed._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (isOnline != null) result.isOnline = isOnline;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  PresenceSubscribed._();

  factory PresenceSubscribed.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresenceSubscribed()..mergeFromBuffer(data, registry);
  factory PresenceSubscribed.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresenceSubscribed()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresenceSubscribed',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresenceSubscribed.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'isOnline')
    ..aInt64(4, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresenceSubscribed clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresenceSubscribed copyWith(void Function(PresenceSubscribed) updates) =>
      super.copyWith((message) => updates(message as PresenceSubscribed))
          as PresenceSubscribed;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PresenceSubscribed() / PresenceSubscribed.new instead')
  static PresenceSubscribed create() => PresenceSubscribed._();
  static $pb.GeneratedMessage $_createMessage() => PresenceSubscribed._();
  @$core.override
  PresenceSubscribed createEmptyInstance() => PresenceSubscribed._();
  @$core.pragma('dart2js:noInline')
  static PresenceSubscribed getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresenceSubscribed>(
          PresenceSubscribed.$_createMessage);
  static PresenceSubscribed? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isOnline => $_getBF(2);
  @$pb.TagNumber(3)
  set isOnline($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsOnline() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsOnline() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expiresAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAtMs() => $_clearField(4);
}

class UnsubscribePresence extends $pb.GeneratedMessage {
  factory UnsubscribePresence({
    $core.List<$core.int>? roomId,
  }) {
    final result = UnsubscribePresence._();
    if (roomId != null) result.roomId = roomId;
    return result;
  }

  UnsubscribePresence._();

  factory UnsubscribePresence.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsubscribePresence()..mergeFromBuffer(data, registry);
  factory UnsubscribePresence.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsubscribePresence()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnsubscribePresence',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UnsubscribePresence.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsubscribePresence clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsubscribePresence copyWith(void Function(UnsubscribePresence) updates) =>
      super.copyWith((message) => updates(message as UnsubscribePresence))
          as UnsubscribePresence;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use UnsubscribePresence() / UnsubscribePresence.new instead')
  static UnsubscribePresence create() => UnsubscribePresence._();
  static $pb.GeneratedMessage $_createMessage() => UnsubscribePresence._();
  @$core.override
  UnsubscribePresence createEmptyInstance() => UnsubscribePresence._();
  @$core.pragma('dart2js:noInline')
  static UnsubscribePresence getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UnsubscribePresence>(
          UnsubscribePresence.$_createMessage);
  static UnsubscribePresence? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);
}

class SubscribeTyping extends $pb.GeneratedMessage {
  factory SubscribeTyping({
    $core.List<$core.int>? roomId,
  }) {
    final result = SubscribeTyping._();
    if (roomId != null) result.roomId = roomId;
    return result;
  }

  SubscribeTyping._();

  factory SubscribeTyping.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubscribeTyping()..mergeFromBuffer(data, registry);
  factory SubscribeTyping.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubscribeTyping()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SubscribeTyping',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SubscribeTyping.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubscribeTyping clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubscribeTyping copyWith(void Function(SubscribeTyping) updates) =>
      super.copyWith((message) => updates(message as SubscribeTyping))
          as SubscribeTyping;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SubscribeTyping() / SubscribeTyping.new instead')
  static SubscribeTyping create() => SubscribeTyping._();
  static $pb.GeneratedMessage $_createMessage() => SubscribeTyping._();
  @$core.override
  SubscribeTyping createEmptyInstance() => SubscribeTyping._();
  @$core.pragma('dart2js:noInline')
  static SubscribeTyping getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SubscribeTyping>(
          SubscribeTyping.$_createMessage);
  static SubscribeTyping? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);
}

class UnsubscribeTyping extends $pb.GeneratedMessage {
  factory UnsubscribeTyping({
    $core.List<$core.int>? roomId,
  }) {
    final result = UnsubscribeTyping._();
    if (roomId != null) result.roomId = roomId;
    return result;
  }

  UnsubscribeTyping._();

  factory UnsubscribeTyping.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsubscribeTyping()..mergeFromBuffer(data, registry);
  factory UnsubscribeTyping.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsubscribeTyping()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnsubscribeTyping',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UnsubscribeTyping.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsubscribeTyping clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsubscribeTyping copyWith(void Function(UnsubscribeTyping) updates) =>
      super.copyWith((message) => updates(message as UnsubscribeTyping))
          as UnsubscribeTyping;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnsubscribeTyping() / UnsubscribeTyping.new instead')
  static UnsubscribeTyping create() => UnsubscribeTyping._();
  static $pb.GeneratedMessage $_createMessage() => UnsubscribeTyping._();
  @$core.override
  UnsubscribeTyping createEmptyInstance() => UnsubscribeTyping._();
  @$core.pragma('dart2js:noInline')
  static UnsubscribeTyping getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnsubscribeTyping>(
          UnsubscribeTyping.$_createMessage);
  static UnsubscribeTyping? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);
}

class SetTypingState extends $pb.GeneratedMessage {
  factory SetTypingState({
    $core.List<$core.int>? roomId,
    $core.bool? isTyping,
  }) {
    final result = SetTypingState._();
    if (roomId != null) result.roomId = roomId;
    if (isTyping != null) result.isTyping = isTyping;
    return result;
  }

  SetTypingState._();

  factory SetTypingState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTypingState()..mergeFromBuffer(data, registry);
  factory SetTypingState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTypingState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTypingState',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SetTypingState.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'isTyping')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTypingState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTypingState copyWith(void Function(SetTypingState) updates) =>
      super.copyWith((message) => updates(message as SetTypingState))
          as SetTypingState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetTypingState() / SetTypingState.new instead')
  static SetTypingState create() => SetTypingState._();
  static $pb.GeneratedMessage $_createMessage() => SetTypingState._();
  @$core.override
  SetTypingState createEmptyInstance() => SetTypingState._();
  @$core.pragma('dart2js:noInline')
  static SetTypingState getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetTypingState>(
          SetTypingState.$_createMessage);
  static SetTypingState? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isTyping => $_getBF(1);
  @$pb.TagNumber(2)
  set isTyping($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsTyping() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsTyping() => $_clearField(2);
}

class TypingStateChanged extends $pb.GeneratedMessage {
  factory TypingStateChanged({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? userId,
    $core.bool? isTyping,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = TypingStateChanged._();
    if (roomId != null) result.roomId = roomId;
    if (userId != null) result.userId = userId;
    if (isTyping != null) result.isTyping = isTyping;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  TypingStateChanged._();

  factory TypingStateChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TypingStateChanged()..mergeFromBuffer(data, registry);
  factory TypingStateChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TypingStateChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TypingStateChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: TypingStateChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'isTyping')
    ..aInt64(4, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TypingStateChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TypingStateChanged copyWith(void Function(TypingStateChanged) updates) =>
      super.copyWith((message) => updates(message as TypingStateChanged))
          as TypingStateChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TypingStateChanged() / TypingStateChanged.new instead')
  static TypingStateChanged create() => TypingStateChanged._();
  static $pb.GeneratedMessage $_createMessage() => TypingStateChanged._();
  @$core.override
  TypingStateChanged createEmptyInstance() => TypingStateChanged._();
  @$core.pragma('dart2js:noInline')
  static TypingStateChanged getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TypingStateChanged>(
          TypingStateChanged.$_createMessage);
  static TypingStateChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get userId => $_getN(1);
  @$pb.TagNumber(2)
  set userId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isTyping => $_getBF(2);
  @$pb.TagNumber(3)
  set isTyping($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsTyping() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsTyping() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expiresAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAtMs() => $_clearField(4);
}

class PresenceChanged extends $pb.GeneratedMessage {
  factory PresenceChanged({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    $core.bool? isOnline,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = PresenceChanged._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (isOnline != null) result.isOnline = isOnline;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  PresenceChanged._();

  factory PresenceChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresenceChanged()..mergeFromBuffer(data, registry);
  factory PresenceChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresenceChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresenceChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresenceChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'isOnline')
    ..aInt64(4, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresenceChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresenceChanged copyWith(void Function(PresenceChanged) updates) =>
      super.copyWith((message) => updates(message as PresenceChanged))
          as PresenceChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PresenceChanged() / PresenceChanged.new instead')
  static PresenceChanged create() => PresenceChanged._();
  static $pb.GeneratedMessage $_createMessage() => PresenceChanged._();
  @$core.override
  PresenceChanged createEmptyInstance() => PresenceChanged._();
  @$core.pragma('dart2js:noInline')
  static PresenceChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PresenceChanged>(
          PresenceChanged.$_createMessage);
  static PresenceChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isOnline => $_getBF(2);
  @$pb.TagNumber(3)
  set isOnline($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsOnline() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsOnline() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expiresAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAtMs() => $_clearField(4);
}

enum MessageContent_Body { text, callRecord, notSet }

class MessageContent extends $pb.GeneratedMessage {
  factory MessageContent({
    $core.String? text,
    $core.Iterable<$core.List<$core.int>>? mediaIds,
    $core.Iterable<$core.List<$core.int>>? mentionedUserIds,
    $core.bool? mentionEveryone,
    $core.Iterable<MessageEntity>? entities,
    $core.List<$core.int>? replyToMessageId,
    CallRecord? callRecord,
  }) {
    final result = MessageContent._();
    if (text != null) result.text = text;
    if (mediaIds != null) result.mediaIds.addAll(mediaIds);
    if (mentionedUserIds != null)
      result.mentionedUserIds.addAll(mentionedUserIds);
    if (mentionEveryone != null) result.mentionEveryone = mentionEveryone;
    if (entities != null) result.entities.addAll(entities);
    if (replyToMessageId != null) result.replyToMessageId = replyToMessageId;
    if (callRecord != null) result.callRecord = callRecord;
    return result;
  }

  MessageContent._();

  factory MessageContent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageContent()..mergeFromBuffer(data, registry);
  factory MessageContent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageContent()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, MessageContent_Body>
      _MessageContent_BodyByTag = {
    1: MessageContent_Body.text,
    7: MessageContent_Body.callRecord,
    0: MessageContent_Body.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageContent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageContent.$_createMessage)
    ..oo(0, [1, 7])
    ..aOS(1, _omitFieldNames ? '' : 'text')
    ..p<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'mediaIds', $pb.PbFieldType.PY)
    ..p<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'mentionedUserIds', $pb.PbFieldType.PY)
    ..aOB(4, _omitFieldNames ? '' : 'mentionEveryone')
    ..pPM<MessageEntity>(5, _omitFieldNames ? '' : 'entities',
        subBuilder: MessageEntity.$_createMessage)
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'replyToMessageId', $pb.PbFieldType.OY)
    ..aOM<CallRecord>(7, _omitFieldNames ? '' : 'callRecord',
        subBuilder: CallRecord.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageContent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageContent copyWith(void Function(MessageContent) updates) =>
      super.copyWith((message) => updates(message as MessageContent))
          as MessageContent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageContent() / MessageContent.new instead')
  static MessageContent create() => MessageContent._();
  static $pb.GeneratedMessage $_createMessage() => MessageContent._();
  @$core.override
  MessageContent createEmptyInstance() => MessageContent._();
  @$core.pragma('dart2js:noInline')
  static MessageContent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageContent>(
          MessageContent.$_createMessage);
  static MessageContent? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(7)
  MessageContent_Body whichBody() =>
      _MessageContent_BodyByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(7)
  void clearBody() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get text => $_getSZ(0);
  @$pb.TagNumber(1)
  set text($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.List<$core.int>> get mediaIds => $_getList(1);

  @$pb.TagNumber(3)
  $pb.PbList<$core.List<$core.int>> get mentionedUserIds => $_getList(2);

  @$pb.TagNumber(4)
  $core.bool get mentionEveryone => $_getBF(3);
  @$pb.TagNumber(4)
  set mentionEveryone($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMentionEveryone() => $_has(3);
  @$pb.TagNumber(4)
  void clearMentionEveryone() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<MessageEntity> get entities => $_getList(4);

  @$pb.TagNumber(6)
  $core.List<$core.int> get replyToMessageId => $_getN(5);
  @$pb.TagNumber(6)
  set replyToMessageId($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasReplyToMessageId() => $_has(5);
  @$pb.TagNumber(6)
  void clearReplyToMessageId() => $_clearField(6);

  @$pb.TagNumber(7)
  CallRecord get callRecord => $_getN(6);
  @$pb.TagNumber(7)
  set callRecord(CallRecord value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasCallRecord() => $_has(6);
  @$pb.TagNumber(7)
  void clearCallRecord() => $_clearField(7);
  @$pb.TagNumber(7)
  CallRecord ensureCallRecord() => $_ensure(6);
}

class MessageEntity extends $pb.GeneratedMessage {
  factory MessageEntity({
    $core.int? offsetUtf16,
    $core.int? lengthUtf16,
    MessageEntityKind? kind,
    $core.String? linkUrl,
  }) {
    final result = MessageEntity._();
    if (offsetUtf16 != null) result.offsetUtf16 = offsetUtf16;
    if (lengthUtf16 != null) result.lengthUtf16 = lengthUtf16;
    if (kind != null) result.kind = kind;
    if (linkUrl != null) result.linkUrl = linkUrl;
    return result;
  }

  MessageEntity._();

  factory MessageEntity.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageEntity()..mergeFromBuffer(data, registry);
  factory MessageEntity.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageEntity()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageEntity',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageEntity.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'offsetUtf16',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'lengthUtf16',
        fieldType: $pb.PbFieldType.OU3)
    ..aE<MessageEntityKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: MessageEntityKind.values)
    ..aOS(4, _omitFieldNames ? '' : 'linkUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageEntity clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageEntity copyWith(void Function(MessageEntity) updates) =>
      super.copyWith((message) => updates(message as MessageEntity))
          as MessageEntity;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageEntity() / MessageEntity.new instead')
  static MessageEntity create() => MessageEntity._();
  static $pb.GeneratedMessage $_createMessage() => MessageEntity._();
  @$core.override
  MessageEntity createEmptyInstance() => MessageEntity._();
  @$core.pragma('dart2js:noInline')
  static MessageEntity getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageEntity>(
          MessageEntity.$_createMessage);
  static MessageEntity? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get offsetUtf16 => $_getIZ(0);
  @$pb.TagNumber(1)
  set offsetUtf16($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOffsetUtf16() => $_has(0);
  @$pb.TagNumber(1)
  void clearOffsetUtf16() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get lengthUtf16 => $_getIZ(1);
  @$pb.TagNumber(2)
  set lengthUtf16($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLengthUtf16() => $_has(1);
  @$pb.TagNumber(2)
  void clearLengthUtf16() => $_clearField(2);

  @$pb.TagNumber(3)
  MessageEntityKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(MessageEntityKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get linkUrl => $_getSZ(3);
  @$pb.TagNumber(4)
  set linkUrl($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLinkUrl() => $_has(3);
  @$pb.TagNumber(4)
  void clearLinkUrl() => $_clearField(4);
}

enum RoomResourceDescriptor_Home { accountId, roomId, notSet }

class RoomResourceDescriptor extends $pb.GeneratedMessage {
  factory RoomResourceDescriptor({
    $core.List<$core.int>? accountId,
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? mediaId,
    $fixnum.Int64? revision,
    $core.String? displayName,
    $core.String? contentType,
    $fixnum.Int64? byteCount,
    $core.List<$core.int>? sha256Checksum,
    ResourceLifecycleState? state,
    $core.int? pixelWidth,
    $core.int? pixelHeight,
    $fixnum.Int64? durationMs,
    $core.List<$core.int>? thumbHash,
  }) {
    final result = RoomResourceDescriptor._();
    if (accountId != null) result.accountId = accountId;
    if (roomId != null) result.roomId = roomId;
    if (mediaId != null) result.mediaId = mediaId;
    if (revision != null) result.revision = revision;
    if (displayName != null) result.displayName = displayName;
    if (contentType != null) result.contentType = contentType;
    if (byteCount != null) result.byteCount = byteCount;
    if (sha256Checksum != null) result.sha256Checksum = sha256Checksum;
    if (state != null) result.state = state;
    if (pixelWidth != null) result.pixelWidth = pixelWidth;
    if (pixelHeight != null) result.pixelHeight = pixelHeight;
    if (durationMs != null) result.durationMs = durationMs;
    if (thumbHash != null) result.thumbHash = thumbHash;
    return result;
  }

  RoomResourceDescriptor._();

  factory RoomResourceDescriptor.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomResourceDescriptor()..mergeFromBuffer(data, registry);
  factory RoomResourceDescriptor.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomResourceDescriptor()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RoomResourceDescriptor_Home>
      _RoomResourceDescriptor_HomeByTag = {
    1: RoomResourceDescriptor_Home.accountId,
    2: RoomResourceDescriptor_Home.roomId,
    0: RoomResourceDescriptor_Home.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomResourceDescriptor',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomResourceDescriptor.$_createMessage)
    ..oo(0, [1, 2])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'accountId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'mediaId', $pb.PbFieldType.OY)
    ..aInt64(4, _omitFieldNames ? '' : 'revision')
    ..aOS(5, _omitFieldNames ? '' : 'displayName')
    ..aOS(6, _omitFieldNames ? '' : 'contentType')
    ..aInt64(7, _omitFieldNames ? '' : 'byteCount')
    ..a<$core.List<$core.int>>(
        8, _omitFieldNames ? '' : 'sha256Checksum', $pb.PbFieldType.OY)
    ..aE<ResourceLifecycleState>(9, _omitFieldNames ? '' : 'state',
        enumValues: ResourceLifecycleState.values)
    ..aI(10, _omitFieldNames ? '' : 'pixelWidth')
    ..aI(11, _omitFieldNames ? '' : 'pixelHeight')
    ..aInt64(12, _omitFieldNames ? '' : 'durationMs')
    ..a<$core.List<$core.int>>(
        13, _omitFieldNames ? '' : 'thumbHash', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomResourceDescriptor clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomResourceDescriptor copyWith(
          void Function(RoomResourceDescriptor) updates) =>
      super.copyWith((message) => updates(message as RoomResourceDescriptor))
          as RoomResourceDescriptor;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomResourceDescriptor() / RoomResourceDescriptor.new instead')
  static RoomResourceDescriptor create() => RoomResourceDescriptor._();
  static $pb.GeneratedMessage $_createMessage() => RoomResourceDescriptor._();
  @$core.override
  RoomResourceDescriptor createEmptyInstance() => RoomResourceDescriptor._();
  @$core.pragma('dart2js:noInline')
  static RoomResourceDescriptor getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomResourceDescriptor>(
          RoomResourceDescriptor.$_createMessage);
  static RoomResourceDescriptor? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  RoomResourceDescriptor_Home whichHome() =>
      _RoomResourceDescriptor_HomeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearHome() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get accountId => $_getN(0);
  @$pb.TagNumber(1)
  set accountId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAccountId() => $_has(0);
  @$pb.TagNumber(1)
  void clearAccountId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get mediaId => $_getN(2);
  @$pb.TagNumber(3)
  set mediaId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMediaId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMediaId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get revision => $_getI64(3);
  @$pb.TagNumber(4)
  set revision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get displayName => $_getSZ(4);
  @$pb.TagNumber(5)
  set displayName($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDisplayName() => $_has(4);
  @$pb.TagNumber(5)
  void clearDisplayName() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get contentType => $_getSZ(5);
  @$pb.TagNumber(6)
  set contentType($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasContentType() => $_has(5);
  @$pb.TagNumber(6)
  void clearContentType() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get byteCount => $_getI64(6);
  @$pb.TagNumber(7)
  set byteCount($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasByteCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearByteCount() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.List<$core.int> get sha256Checksum => $_getN(7);
  @$pb.TagNumber(8)
  set sha256Checksum($core.List<$core.int> value) => $_setBytes(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSha256Checksum() => $_has(7);
  @$pb.TagNumber(8)
  void clearSha256Checksum() => $_clearField(8);

  @$pb.TagNumber(9)
  ResourceLifecycleState get state => $_getN(8);
  @$pb.TagNumber(9)
  set state(ResourceLifecycleState value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasState() => $_has(8);
  @$pb.TagNumber(9)
  void clearState() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.int get pixelWidth => $_getIZ(9);
  @$pb.TagNumber(10)
  set pixelWidth($core.int value) => $_setSignedInt32(9, value);
  @$pb.TagNumber(10)
  $core.bool hasPixelWidth() => $_has(9);
  @$pb.TagNumber(10)
  void clearPixelWidth() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.int get pixelHeight => $_getIZ(10);
  @$pb.TagNumber(11)
  set pixelHeight($core.int value) => $_setSignedInt32(10, value);
  @$pb.TagNumber(11)
  $core.bool hasPixelHeight() => $_has(10);
  @$pb.TagNumber(11)
  void clearPixelHeight() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get durationMs => $_getI64(11);
  @$pb.TagNumber(12)
  set durationMs($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasDurationMs() => $_has(11);
  @$pb.TagNumber(12)
  void clearDurationMs() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.List<$core.int> get thumbHash => $_getN(12);
  @$pb.TagNumber(13)
  set thumbHash($core.List<$core.int> value) => $_setBytes(12, value);
  @$pb.TagNumber(13)
  $core.bool hasThumbHash() => $_has(12);
  @$pb.TagNumber(13)
  void clearThumbHash() => $_clearField(13);
}

class MediaPresentation extends $pb.GeneratedMessage {
  factory MediaPresentation({
    $core.List<$core.int>? mediaId,
    MediaKind? kind,
    $core.String? contentType,
    $fixnum.Int64? byteCount,
    RoomResourceDescriptor? resourceDescriptor,
  }) {
    final result = MediaPresentation._();
    if (mediaId != null) result.mediaId = mediaId;
    if (kind != null) result.kind = kind;
    if (contentType != null) result.contentType = contentType;
    if (byteCount != null) result.byteCount = byteCount;
    if (resourceDescriptor != null)
      result.resourceDescriptor = resourceDescriptor;
    return result;
  }

  MediaPresentation._();

  factory MediaPresentation.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaPresentation()..mergeFromBuffer(data, registry);
  factory MediaPresentation.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaPresentation()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MediaPresentation',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MediaPresentation.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'mediaId', $pb.PbFieldType.OY)
    ..aE<MediaKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: MediaKind.values)
    ..aOS(3, _omitFieldNames ? '' : 'contentType')
    ..aInt64(4, _omitFieldNames ? '' : 'byteCount')
    ..aOM<RoomResourceDescriptor>(
        5, _omitFieldNames ? '' : 'resourceDescriptor',
        subBuilder: RoomResourceDescriptor.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaPresentation clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaPresentation copyWith(void Function(MediaPresentation) updates) =>
      super.copyWith((message) => updates(message as MediaPresentation))
          as MediaPresentation;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MediaPresentation() / MediaPresentation.new instead')
  static MediaPresentation create() => MediaPresentation._();
  static $pb.GeneratedMessage $_createMessage() => MediaPresentation._();
  @$core.override
  MediaPresentation createEmptyInstance() => MediaPresentation._();
  @$core.pragma('dart2js:noInline')
  static MediaPresentation getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MediaPresentation>(
          MediaPresentation.$_createMessage);
  static MediaPresentation? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get mediaId => $_getN(0);
  @$pb.TagNumber(1)
  set mediaId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMediaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMediaId() => $_clearField(1);

  @$pb.TagNumber(2)
  MediaKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(MediaKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get contentType => $_getSZ(2);
  @$pb.TagNumber(3)
  set contentType($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasContentType() => $_has(2);
  @$pb.TagNumber(3)
  void clearContentType() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get byteCount => $_getI64(3);
  @$pb.TagNumber(4)
  set byteCount($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByteCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearByteCount() => $_clearField(4);

  @$pb.TagNumber(5)
  RoomResourceDescriptor get resourceDescriptor => $_getN(4);
  @$pb.TagNumber(5)
  set resourceDescriptor(RoomResourceDescriptor value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasResourceDescriptor() => $_has(4);
  @$pb.TagNumber(5)
  void clearResourceDescriptor() => $_clearField(5);
  @$pb.TagNumber(5)
  RoomResourceDescriptor ensureResourceDescriptor() => $_ensure(4);
}

class MessageAccepted extends $pb.GeneratedMessage {
  factory MessageAccepted({
    $core.List<$core.int>? messageId,
    $core.List<$core.int>? roomId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = MessageAccepted._();
    if (messageId != null) result.messageId = messageId;
    if (roomId != null) result.roomId = roomId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  MessageAccepted._();

  factory MessageAccepted.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageAccepted()..mergeFromBuffer(data, registry);
  factory MessageAccepted.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageAccepted()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageAccepted',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageAccepted.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageAccepted clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageAccepted copyWith(void Function(MessageAccepted) updates) =>
      super.copyWith((message) => updates(message as MessageAccepted))
          as MessageAccepted;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageAccepted() / MessageAccepted.new instead')
  static MessageAccepted create() => MessageAccepted._();
  static $pb.GeneratedMessage $_createMessage() => MessageAccepted._();
  @$core.override
  MessageAccepted createEmptyInstance() => MessageAccepted._();
  @$core.pragma('dart2js:noInline')
  static MessageAccepted getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageAccepted>(
          MessageAccepted.$_createMessage);
  static MessageAccepted? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get messageId => $_getN(0);
  @$pb.TagNumber(1)
  set messageId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessageId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get roomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set roomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasServerCreatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearServerCreatedAtMs() => $_clearField(4);
}

class MemberMuted extends $pb.GeneratedMessage {
  factory MemberMuted({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    $fixnum.Int64? muteUntilMs,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = MemberMuted._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (muteUntilMs != null) result.muteUntilMs = muteUntilMs;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  MemberMuted._();

  factory MemberMuted.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MemberMuted()..mergeFromBuffer(data, registry);
  factory MemberMuted.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MemberMuted()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MemberMuted',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MemberMuted.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aInt64(3, _omitFieldNames ? '' : 'muteUntilMs')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(5, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MemberMuted clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MemberMuted copyWith(void Function(MemberMuted) updates) =>
      super.copyWith((message) => updates(message as MemberMuted))
          as MemberMuted;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MemberMuted() / MemberMuted.new instead')
  static MemberMuted create() => MemberMuted._();
  static $pb.GeneratedMessage $_createMessage() => MemberMuted._();
  @$core.override
  MemberMuted createEmptyInstance() => MemberMuted._();
  @$core.pragma('dart2js:noInline')
  static MemberMuted getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MemberMuted>(
          MemberMuted.$_createMessage);
  static MemberMuted? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get muteUntilMs => $_getI64(2);
  @$pb.TagNumber(3)
  set muteUntilMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMuteUntilMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearMuteUntilMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasServerCreatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearServerCreatedAtMs() => $_clearField(5);
}

class MemberRemovedByModerator extends $pb.GeneratedMessage {
  factory MemberRemovedByModerator({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    $fixnum.Int64? membershipRevision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = MemberRemovedByModerator._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  MemberRemovedByModerator._();

  factory MemberRemovedByModerator.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MemberRemovedByModerator()..mergeFromBuffer(data, registry);
  factory MemberRemovedByModerator.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MemberRemovedByModerator()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MemberRemovedByModerator',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MemberRemovedByModerator.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(5, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MemberRemovedByModerator clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MemberRemovedByModerator copyWith(
          void Function(MemberRemovedByModerator) updates) =>
      super.copyWith((message) => updates(message as MemberRemovedByModerator))
          as MemberRemovedByModerator;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MemberRemovedByModerator() / MemberRemovedByModerator.new instead')
  static MemberRemovedByModerator create() => MemberRemovedByModerator._();
  static $pb.GeneratedMessage $_createMessage() => MemberRemovedByModerator._();
  @$core.override
  MemberRemovedByModerator createEmptyInstance() =>
      MemberRemovedByModerator._();
  @$core.pragma('dart2js:noInline')
  static MemberRemovedByModerator getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MemberRemovedByModerator>(
          MemberRemovedByModerator.$_createMessage);
  static MemberRemovedByModerator? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get membershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasServerCreatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearServerCreatedAtMs() => $_clearField(5);
}

class MembershipChanged extends $pb.GeneratedMessage {
  factory MembershipChanged({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    MembershipChangeAction? action,
    $fixnum.Int64? membershipRevision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = MembershipChanged._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (action != null) result.action = action;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  MembershipChanged._();

  factory MembershipChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MembershipChanged()..mergeFromBuffer(data, registry);
  factory MembershipChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MembershipChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MembershipChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MembershipChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aE<MembershipChangeAction>(3, _omitFieldNames ? '' : 'action',
        enumValues: MembershipChangeAction.values)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(6, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MembershipChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MembershipChanged copyWith(void Function(MembershipChanged) updates) =>
      super.copyWith((message) => updates(message as MembershipChanged))
          as MembershipChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MembershipChanged() / MembershipChanged.new instead')
  static MembershipChanged create() => MembershipChanged._();
  static $pb.GeneratedMessage $_createMessage() => MembershipChanged._();
  @$core.override
  MembershipChanged createEmptyInstance() => MembershipChanged._();
  @$core.pragma('dart2js:noInline')
  static MembershipChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MembershipChanged>(
          MembershipChanged.$_createMessage);
  static MembershipChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  MembershipChangeAction get action => $_getN(2);
  @$pb.TagNumber(3)
  set action(MembershipChangeAction value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasAction() => $_has(2);
  @$pb.TagNumber(3)
  void clearAction() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get membershipRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMembershipRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMembershipRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get roomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set roomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomSequence() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServerCreatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearServerCreatedAtMs() => $_clearField(6);
}

class MessageWithdrawn extends $pb.GeneratedMessage {
  factory MessageWithdrawn({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $fixnum.Int64? messageRevision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = MessageWithdrawn._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (messageRevision != null) result.messageRevision = messageRevision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  MessageWithdrawn._();

  factory MessageWithdrawn.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageWithdrawn()..mergeFromBuffer(data, registry);
  factory MessageWithdrawn.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageWithdrawn()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageWithdrawn',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageWithdrawn.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'messageRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(5, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageWithdrawn clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageWithdrawn copyWith(void Function(MessageWithdrawn) updates) =>
      super.copyWith((message) => updates(message as MessageWithdrawn))
          as MessageWithdrawn;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageWithdrawn() / MessageWithdrawn.new instead')
  static MessageWithdrawn create() => MessageWithdrawn._();
  static $pb.GeneratedMessage $_createMessage() => MessageWithdrawn._();
  @$core.override
  MessageWithdrawn createEmptyInstance() => MessageWithdrawn._();
  @$core.pragma('dart2js:noInline')
  static MessageWithdrawn getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageWithdrawn>(
          MessageWithdrawn.$_createMessage);
  static MessageWithdrawn? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get messageRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set messageRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasServerCreatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearServerCreatedAtMs() => $_clearField(5);
}

class MessageEdited extends $pb.GeneratedMessage {
  factory MessageEdited({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $core.String? text,
    $fixnum.Int64? messageRevision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = MessageEdited._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (text != null) result.text = text;
    if (messageRevision != null) result.messageRevision = messageRevision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  MessageEdited._();

  factory MessageEdited.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageEdited()..mergeFromBuffer(data, registry);
  factory MessageEdited.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageEdited()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageEdited',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: MessageEdited.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'text')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'messageRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(6, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageEdited clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageEdited copyWith(void Function(MessageEdited) updates) =>
      super.copyWith((message) => updates(message as MessageEdited))
          as MessageEdited;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageEdited() / MessageEdited.new instead')
  static MessageEdited create() => MessageEdited._();
  static $pb.GeneratedMessage $_createMessage() => MessageEdited._();
  @$core.override
  MessageEdited createEmptyInstance() => MessageEdited._();
  @$core.pragma('dart2js:noInline')
  static MessageEdited getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageEdited>(
          MessageEdited.$_createMessage);
  static MessageEdited? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get text => $_getSZ(2);
  @$pb.TagNumber(3)
  set text($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasText() => $_has(2);
  @$pb.TagNumber(3)
  void clearText() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get messageRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set messageRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessageRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessageRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get roomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set roomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomSequence() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServerCreatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearServerCreatedAtMs() => $_clearField(6);
}

class RecordReadReceipt extends $pb.GeneratedMessage {
  factory RecordReadReceipt({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? operationId,
    $fixnum.Int64? readThroughRoomSequence,
  }) {
    final result = RecordReadReceipt._();
    if (roomId != null) result.roomId = roomId;
    if (operationId != null) result.operationId = operationId;
    if (readThroughRoomSequence != null)
      result.readThroughRoomSequence = readThroughRoomSequence;
    return result;
  }

  RecordReadReceipt._();

  factory RecordReadReceipt.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordReadReceipt()..mergeFromBuffer(data, registry);
  factory RecordReadReceipt.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RecordReadReceipt()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordReadReceipt',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RecordReadReceipt.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'operationId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'readThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordReadReceipt clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordReadReceipt copyWith(void Function(RecordReadReceipt) updates) =>
      super.copyWith((message) => updates(message as RecordReadReceipt))
          as RecordReadReceipt;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RecordReadReceipt() / RecordReadReceipt.new instead')
  static RecordReadReceipt create() => RecordReadReceipt._();
  static $pb.GeneratedMessage $_createMessage() => RecordReadReceipt._();
  @$core.override
  RecordReadReceipt createEmptyInstance() => RecordReadReceipt._();
  @$core.pragma('dart2js:noInline')
  static RecordReadReceipt getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RecordReadReceipt>(
          RecordReadReceipt.$_createMessage);
  static RecordReadReceipt? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get operationId => $_getN(1);
  @$pb.TagNumber(2)
  set operationId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOperationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearOperationId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get readThroughRoomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set readThroughRoomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasReadThroughRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearReadThroughRoomSequence() => $_clearField(3);
}

class ReadReceiptRecorded extends $pb.GeneratedMessage {
  factory ReadReceiptRecorded({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? userId,
    $fixnum.Int64? readThroughRoomSequence,
    $fixnum.Int64? recordedAtMs,
  }) {
    final result = ReadReceiptRecorded._();
    if (roomId != null) result.roomId = roomId;
    if (userId != null) result.userId = userId;
    if (readThroughRoomSequence != null)
      result.readThroughRoomSequence = readThroughRoomSequence;
    if (recordedAtMs != null) result.recordedAtMs = recordedAtMs;
    return result;
  }

  ReadReceiptRecorded._();

  factory ReadReceiptRecorded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptRecorded()..mergeFromBuffer(data, registry);
  factory ReadReceiptRecorded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptRecorded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReadReceiptRecorded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ReadReceiptRecorded.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'readThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'recordedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptRecorded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptRecorded copyWith(void Function(ReadReceiptRecorded) updates) =>
      super.copyWith((message) => updates(message as ReadReceiptRecorded))
          as ReadReceiptRecorded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ReadReceiptRecorded() / ReadReceiptRecorded.new instead')
  static ReadReceiptRecorded create() => ReadReceiptRecorded._();
  static $pb.GeneratedMessage $_createMessage() => ReadReceiptRecorded._();
  @$core.override
  ReadReceiptRecorded createEmptyInstance() => ReadReceiptRecorded._();
  @$core.pragma('dart2js:noInline')
  static ReadReceiptRecorded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReadReceiptRecorded>(
          ReadReceiptRecorded.$_createMessage);
  static ReadReceiptRecorded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get userId => $_getN(1);
  @$pb.TagNumber(2)
  set userId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get readThroughRoomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set readThroughRoomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasReadThroughRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearReadThroughRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get recordedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set recordedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRecordedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearRecordedAtMs() => $_clearField(4);
}

class ListRoomMembers extends $pb.GeneratedMessage {
  factory ListRoomMembers({
    $core.List<$core.int>? roomId,
    $core.String? cursor,
    $core.int? pageSize,
  }) {
    final result = ListRoomMembers._();
    if (roomId != null) result.roomId = roomId;
    if (cursor != null) result.cursor = cursor;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  ListRoomMembers._();

  factory ListRoomMembers.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListRoomMembers()..mergeFromBuffer(data, registry);
  factory ListRoomMembers.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListRoomMembers()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListRoomMembers',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ListRoomMembers.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'cursor')
    ..aI(3, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRoomMembers clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRoomMembers copyWith(void Function(ListRoomMembers) updates) =>
      super.copyWith((message) => updates(message as ListRoomMembers))
          as ListRoomMembers;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListRoomMembers() / ListRoomMembers.new instead')
  static ListRoomMembers create() => ListRoomMembers._();
  static $pb.GeneratedMessage $_createMessage() => ListRoomMembers._();
  @$core.override
  ListRoomMembers createEmptyInstance() => ListRoomMembers._();
  @$core.pragma('dart2js:noInline')
  static ListRoomMembers getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListRoomMembers>(
          ListRoomMembers.$_createMessage);
  static ListRoomMembers? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get cursor => $_getSZ(1);
  @$pb.TagNumber(2)
  set cursor($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCursor() => $_has(1);
  @$pb.TagNumber(2)
  void clearCursor() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);
}

class RoomMember extends $pb.GeneratedMessage {
  factory RoomMember({
    $core.List<$core.int>? userId,
    RoomMembershipRole? role,
  }) {
    final result = RoomMember._();
    if (userId != null) result.userId = userId;
    if (role != null) result.role = role;
    return result;
  }

  RoomMember._();

  factory RoomMember.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMember()..mergeFromBuffer(data, registry);
  factory RoomMember.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMember()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMember',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMember.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aE<RoomMembershipRole>(2, _omitFieldNames ? '' : 'role',
        enumValues: RoomMembershipRole.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMember clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMember copyWith(void Function(RoomMember) updates) =>
      super.copyWith((message) => updates(message as RoomMember)) as RoomMember;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomMember() / RoomMember.new instead')
  static RoomMember create() => RoomMember._();
  static $pb.GeneratedMessage $_createMessage() => RoomMember._();
  @$core.override
  RoomMember createEmptyInstance() => RoomMember._();
  @$core.pragma('dart2js:noInline')
  static RoomMember getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMember>(RoomMember.$_createMessage);
  static RoomMember? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  RoomMembershipRole get role => $_getN(1);
  @$pb.TagNumber(2)
  set role(RoomMembershipRole value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearRole() => $_clearField(2);
}

class RoomMembersPage extends $pb.GeneratedMessage {
  factory RoomMembersPage({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? membershipRevision,
    $core.Iterable<RoomMember>? members,
    $core.String? nextCursor,
    RoomMembershipRole? actorRole,
  }) {
    final result = RoomMembersPage._();
    if (roomId != null) result.roomId = roomId;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (members != null) result.members.addAll(members);
    if (nextCursor != null) result.nextCursor = nextCursor;
    if (actorRole != null) result.actorRole = actorRole;
    return result;
  }

  RoomMembersPage._();

  factory RoomMembersPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMembersPage()..mergeFromBuffer(data, registry);
  factory RoomMembersPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMembersPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMembersPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMembersPage.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<RoomMember>(3, _omitFieldNames ? '' : 'members',
        subBuilder: RoomMember.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'nextCursor')
    ..aE<RoomMembershipRole>(5, _omitFieldNames ? '' : 'actorRole',
        enumValues: RoomMembershipRole.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMembersPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMembersPage copyWith(void Function(RoomMembersPage) updates) =>
      super.copyWith((message) => updates(message as RoomMembersPage))
          as RoomMembersPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomMembersPage() / RoomMembersPage.new instead')
  static RoomMembersPage create() => RoomMembersPage._();
  static $pb.GeneratedMessage $_createMessage() => RoomMembersPage._();
  @$core.override
  RoomMembersPage createEmptyInstance() => RoomMembersPage._();
  @$core.pragma('dart2js:noInline')
  static RoomMembersPage getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RoomMembersPage>(
          RoomMembersPage.$_createMessage);
  static RoomMembersPage? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get membershipRevision => $_getI64(1);
  @$pb.TagNumber(2)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMembershipRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearMembershipRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<RoomMember> get members => $_getList(2);

  @$pb.TagNumber(4)
  $core.String get nextCursor => $_getSZ(3);
  @$pb.TagNumber(4)
  set nextCursor($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNextCursor() => $_has(3);
  @$pb.TagNumber(4)
  void clearNextCursor() => $_clearField(4);

  @$pb.TagNumber(5)
  RoomMembershipRole get actorRole => $_getN(4);
  @$pb.TagNumber(5)
  set actorRole(RoomMembershipRole value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasActorRole() => $_has(4);
  @$pb.TagNumber(5)
  void clearActorRole() => $_clearField(5);
}

class UserRoomDirectoryList extends $pb.GeneratedMessage {
  factory UserRoomDirectoryList({
    $core.String? cursor,
    $core.int? pageSize,
  }) {
    final result = UserRoomDirectoryList._();
    if (cursor != null) result.cursor = cursor;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  UserRoomDirectoryList._();

  factory UserRoomDirectoryList.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserRoomDirectoryList()..mergeFromBuffer(data, registry);
  factory UserRoomDirectoryList.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserRoomDirectoryList()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserRoomDirectoryList',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UserRoomDirectoryList.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'cursor')
    ..aI(2, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserRoomDirectoryList clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserRoomDirectoryList copyWith(
          void Function(UserRoomDirectoryList) updates) =>
      super.copyWith((message) => updates(message as UserRoomDirectoryList))
          as UserRoomDirectoryList;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UserRoomDirectoryList() / UserRoomDirectoryList.new instead')
  static UserRoomDirectoryList create() => UserRoomDirectoryList._();
  static $pb.GeneratedMessage $_createMessage() => UserRoomDirectoryList._();
  @$core.override
  UserRoomDirectoryList createEmptyInstance() => UserRoomDirectoryList._();
  @$core.pragma('dart2js:noInline')
  static UserRoomDirectoryList getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UserRoomDirectoryList>(
          UserRoomDirectoryList.$_createMessage);
  static UserRoomDirectoryList? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get cursor => $_getSZ(0);
  @$pb.TagNumber(1)
  set cursor($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCursor() => $_has(0);
  @$pb.TagNumber(1)
  void clearCursor() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);
}

class UserRoomDirectoryEntry extends $pb.GeneratedMessage {
  factory UserRoomDirectoryEntry({
    $core.List<$core.int>? roomId,
    RoomKind? roomKind,
    $fixnum.Int64? viewerMembershipRevision,
    $fixnum.Int64? ownerEpoch,
  }) {
    final result = UserRoomDirectoryEntry._();
    if (roomId != null) result.roomId = roomId;
    if (roomKind != null) result.roomKind = roomKind;
    if (viewerMembershipRevision != null)
      result.viewerMembershipRevision = viewerMembershipRevision;
    if (ownerEpoch != null) result.ownerEpoch = ownerEpoch;
    return result;
  }

  UserRoomDirectoryEntry._();

  factory UserRoomDirectoryEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserRoomDirectoryEntry()..mergeFromBuffer(data, registry);
  factory UserRoomDirectoryEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserRoomDirectoryEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserRoomDirectoryEntry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UserRoomDirectoryEntry.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<RoomKind>(2, _omitFieldNames ? '' : 'roomKind',
        enumValues: RoomKind.values)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'viewerMembershipRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'ownerEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserRoomDirectoryEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserRoomDirectoryEntry copyWith(
          void Function(UserRoomDirectoryEntry) updates) =>
      super.copyWith((message) => updates(message as UserRoomDirectoryEntry))
          as UserRoomDirectoryEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UserRoomDirectoryEntry() / UserRoomDirectoryEntry.new instead')
  static UserRoomDirectoryEntry create() => UserRoomDirectoryEntry._();
  static $pb.GeneratedMessage $_createMessage() => UserRoomDirectoryEntry._();
  @$core.override
  UserRoomDirectoryEntry createEmptyInstance() => UserRoomDirectoryEntry._();
  @$core.pragma('dart2js:noInline')
  static UserRoomDirectoryEntry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UserRoomDirectoryEntry>(
          UserRoomDirectoryEntry.$_createMessage);
  static UserRoomDirectoryEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  RoomKind get roomKind => $_getN(1);
  @$pb.TagNumber(2)
  set roomKind(RoomKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomKind() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get viewerMembershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set viewerMembershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasViewerMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearViewerMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get ownerEpoch => $_getI64(3);
  @$pb.TagNumber(4)
  set ownerEpoch($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOwnerEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearOwnerEpoch() => $_clearField(4);
}

class UserRoomDirectoryPage extends $pb.GeneratedMessage {
  factory UserRoomDirectoryPage({
    $core.Iterable<UserRoomDirectoryEntry>? rooms,
    $core.String? nextCursor,
    $core.String? topologyGeneration,
  }) {
    final result = UserRoomDirectoryPage._();
    if (rooms != null) result.rooms.addAll(rooms);
    if (nextCursor != null) result.nextCursor = nextCursor;
    if (topologyGeneration != null)
      result.topologyGeneration = topologyGeneration;
    return result;
  }

  UserRoomDirectoryPage._();

  factory UserRoomDirectoryPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserRoomDirectoryPage()..mergeFromBuffer(data, registry);
  factory UserRoomDirectoryPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserRoomDirectoryPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserRoomDirectoryPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UserRoomDirectoryPage.$_createMessage)
    ..pPM<UserRoomDirectoryEntry>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: UserRoomDirectoryEntry.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextCursor')
    ..aOS(3, _omitFieldNames ? '' : 'topologyGeneration')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserRoomDirectoryPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserRoomDirectoryPage copyWith(
          void Function(UserRoomDirectoryPage) updates) =>
      super.copyWith((message) => updates(message as UserRoomDirectoryPage))
          as UserRoomDirectoryPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UserRoomDirectoryPage() / UserRoomDirectoryPage.new instead')
  static UserRoomDirectoryPage create() => UserRoomDirectoryPage._();
  static $pb.GeneratedMessage $_createMessage() => UserRoomDirectoryPage._();
  @$core.override
  UserRoomDirectoryPage createEmptyInstance() => UserRoomDirectoryPage._();
  @$core.pragma('dart2js:noInline')
  static UserRoomDirectoryPage getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UserRoomDirectoryPage>(
          UserRoomDirectoryPage.$_createMessage);
  static UserRoomDirectoryPage? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<UserRoomDirectoryEntry> get rooms => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextCursor => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextCursor($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextCursor() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextCursor() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get topologyGeneration => $_getSZ(2);
  @$pb.TagNumber(3)
  set topologyGeneration($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTopologyGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearTopologyGeneration() => $_clearField(3);
}

class RoomSyncStateBatch extends $pb.GeneratedMessage {
  factory RoomSyncStateBatch({
    $core.Iterable<$core.List<$core.int>>? roomIds,
  }) {
    final result = RoomSyncStateBatch._();
    if (roomIds != null) result.roomIds.addAll(roomIds);
    return result;
  }

  RoomSyncStateBatch._();

  factory RoomSyncStateBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateBatch()..mergeFromBuffer(data, registry);
  factory RoomSyncStateBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomSyncStateBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomSyncStateBatch.$_createMessage)
    ..p<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomIds', $pb.PbFieldType.PY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateBatch copyWith(void Function(RoomSyncStateBatch) updates) =>
      super.copyWith((message) => updates(message as RoomSyncStateBatch))
          as RoomSyncStateBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomSyncStateBatch() / RoomSyncStateBatch.new instead')
  static RoomSyncStateBatch create() => RoomSyncStateBatch._();
  static $pb.GeneratedMessage $_createMessage() => RoomSyncStateBatch._();
  @$core.override
  RoomSyncStateBatch createEmptyInstance() => RoomSyncStateBatch._();
  @$core.pragma('dart2js:noInline')
  static RoomSyncStateBatch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomSyncStateBatch>(
          RoomSyncStateBatch.$_createMessage);
  static RoomSyncStateBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.List<$core.int>> get roomIds => $_getList(0);
}

class RoomSyncState extends $pb.GeneratedMessage {
  factory RoomSyncState({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? ownerEpoch,
    $fixnum.Int64? viewerMembershipRevision,
    $fixnum.Int64? head,
    $fixnum.Int64? trimmedThrough,
    $fixnum.Int64? readThrough,
    $fixnum.Int64? latestOwnMessageSequence,
    $fixnum.Int64? unreadCount,
  }) {
    final result = RoomSyncState._();
    if (roomId != null) result.roomId = roomId;
    if (ownerEpoch != null) result.ownerEpoch = ownerEpoch;
    if (viewerMembershipRevision != null)
      result.viewerMembershipRevision = viewerMembershipRevision;
    if (head != null) result.head = head;
    if (trimmedThrough != null) result.trimmedThrough = trimmedThrough;
    if (readThrough != null) result.readThrough = readThrough;
    if (latestOwnMessageSequence != null)
      result.latestOwnMessageSequence = latestOwnMessageSequence;
    if (unreadCount != null) result.unreadCount = unreadCount;
    return result;
  }

  RoomSyncState._();

  factory RoomSyncState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncState()..mergeFromBuffer(data, registry);
  factory RoomSyncState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomSyncState',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomSyncState.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'ownerEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'viewerMembershipRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(4, _omitFieldNames ? '' : 'head', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'trimmedThrough', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'readThrough', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(7, _omitFieldNames ? '' : 'latestOwnMessageSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'unreadCount', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncState copyWith(void Function(RoomSyncState) updates) =>
      super.copyWith((message) => updates(message as RoomSyncState))
          as RoomSyncState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomSyncState() / RoomSyncState.new instead')
  static RoomSyncState create() => RoomSyncState._();
  static $pb.GeneratedMessage $_createMessage() => RoomSyncState._();
  @$core.override
  RoomSyncState createEmptyInstance() => RoomSyncState._();
  @$core.pragma('dart2js:noInline')
  static RoomSyncState getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RoomSyncState>(
          RoomSyncState.$_createMessage);
  static RoomSyncState? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get ownerEpoch => $_getI64(1);
  @$pb.TagNumber(2)
  set ownerEpoch($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOwnerEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearOwnerEpoch() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get viewerMembershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set viewerMembershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasViewerMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearViewerMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get head => $_getI64(3);
  @$pb.TagNumber(4)
  set head($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasHead() => $_has(3);
  @$pb.TagNumber(4)
  void clearHead() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get trimmedThrough => $_getI64(4);
  @$pb.TagNumber(5)
  set trimmedThrough($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTrimmedThrough() => $_has(4);
  @$pb.TagNumber(5)
  void clearTrimmedThrough() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get readThrough => $_getI64(5);
  @$pb.TagNumber(6)
  set readThrough($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasReadThrough() => $_has(5);
  @$pb.TagNumber(6)
  void clearReadThrough() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get latestOwnMessageSequence => $_getI64(6);
  @$pb.TagNumber(7)
  set latestOwnMessageSequence($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasLatestOwnMessageSequence() => $_has(6);
  @$pb.TagNumber(7)
  void clearLatestOwnMessageSequence() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get unreadCount => $_getI64(7);
  @$pb.TagNumber(8)
  set unreadCount($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasUnreadCount() => $_has(7);
  @$pb.TagNumber(8)
  void clearUnreadCount() => $_clearField(8);
}

class RoomSyncStateUnavailable extends $pb.GeneratedMessage {
  factory RoomSyncStateUnavailable() => RoomSyncStateUnavailable._();

  RoomSyncStateUnavailable._();

  factory RoomSyncStateUnavailable.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateUnavailable()..mergeFromBuffer(data, registry);
  factory RoomSyncStateUnavailable.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateUnavailable()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomSyncStateUnavailable',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomSyncStateUnavailable.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateUnavailable clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateUnavailable copyWith(
          void Function(RoomSyncStateUnavailable) updates) =>
      super.copyWith((message) => updates(message as RoomSyncStateUnavailable))
          as RoomSyncStateUnavailable;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomSyncStateUnavailable() / RoomSyncStateUnavailable.new instead')
  static RoomSyncStateUnavailable create() => RoomSyncStateUnavailable._();
  static $pb.GeneratedMessage $_createMessage() => RoomSyncStateUnavailable._();
  @$core.override
  RoomSyncStateUnavailable createEmptyInstance() =>
      RoomSyncStateUnavailable._();
  @$core.pragma('dart2js:noInline')
  static RoomSyncStateUnavailable getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomSyncStateUnavailable>(
          RoomSyncStateUnavailable.$_createMessage);
  static RoomSyncStateUnavailable? _defaultInstance;
}

class RoomSyncStateRetry extends $pb.GeneratedMessage {
  factory RoomSyncStateRetry({
    $core.int? retryAfterSeconds,
  }) {
    final result = RoomSyncStateRetry._();
    if (retryAfterSeconds != null) result.retryAfterSeconds = retryAfterSeconds;
    return result;
  }

  RoomSyncStateRetry._();

  factory RoomSyncStateRetry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateRetry()..mergeFromBuffer(data, registry);
  factory RoomSyncStateRetry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateRetry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomSyncStateRetry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomSyncStateRetry.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'retryAfterSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateRetry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateRetry copyWith(void Function(RoomSyncStateRetry) updates) =>
      super.copyWith((message) => updates(message as RoomSyncStateRetry))
          as RoomSyncStateRetry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomSyncStateRetry() / RoomSyncStateRetry.new instead')
  static RoomSyncStateRetry create() => RoomSyncStateRetry._();
  static $pb.GeneratedMessage $_createMessage() => RoomSyncStateRetry._();
  @$core.override
  RoomSyncStateRetry createEmptyInstance() => RoomSyncStateRetry._();
  @$core.pragma('dart2js:noInline')
  static RoomSyncStateRetry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomSyncStateRetry>(
          RoomSyncStateRetry.$_createMessage);
  static RoomSyncStateRetry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get retryAfterSeconds => $_getIZ(0);
  @$pb.TagNumber(1)
  set retryAfterSeconds($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRetryAfterSeconds() => $_has(0);
  @$pb.TagNumber(1)
  void clearRetryAfterSeconds() => $_clearField(1);
}

enum RoomSyncStateResult_Result { state, unavailable, retry, notSet }

class RoomSyncStateResult extends $pb.GeneratedMessage {
  factory RoomSyncStateResult({
    $core.List<$core.int>? roomId,
    RoomSyncState? state,
    RoomSyncStateUnavailable? unavailable,
    RoomSyncStateRetry? retry,
  }) {
    final result = RoomSyncStateResult._();
    if (roomId != null) result.roomId = roomId;
    if (state != null) result.state = state;
    if (unavailable != null) result.unavailable = unavailable;
    if (retry != null) result.retry = retry;
    return result;
  }

  RoomSyncStateResult._();

  factory RoomSyncStateResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateResult()..mergeFromBuffer(data, registry);
  factory RoomSyncStateResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateResult()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RoomSyncStateResult_Result>
      _RoomSyncStateResult_ResultByTag = {
    2: RoomSyncStateResult_Result.state,
    3: RoomSyncStateResult_Result.unavailable,
    4: RoomSyncStateResult_Result.retry,
    0: RoomSyncStateResult_Result.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomSyncStateResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomSyncStateResult.$_createMessage)
    ..oo(0, [2, 3, 4])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOM<RoomSyncState>(2, _omitFieldNames ? '' : 'state',
        subBuilder: RoomSyncState.$_createMessage)
    ..aOM<RoomSyncStateUnavailable>(3, _omitFieldNames ? '' : 'unavailable',
        subBuilder: RoomSyncStateUnavailable.$_createMessage)
    ..aOM<RoomSyncStateRetry>(4, _omitFieldNames ? '' : 'retry',
        subBuilder: RoomSyncStateRetry.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateResult copyWith(void Function(RoomSyncStateResult) updates) =>
      super.copyWith((message) => updates(message as RoomSyncStateResult))
          as RoomSyncStateResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use RoomSyncStateResult() / RoomSyncStateResult.new instead')
  static RoomSyncStateResult create() => RoomSyncStateResult._();
  static $pb.GeneratedMessage $_createMessage() => RoomSyncStateResult._();
  @$core.override
  RoomSyncStateResult createEmptyInstance() => RoomSyncStateResult._();
  @$core.pragma('dart2js:noInline')
  static RoomSyncStateResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomSyncStateResult>(
          RoomSyncStateResult.$_createMessage);
  static RoomSyncStateResult? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  RoomSyncStateResult_Result whichResult() =>
      _RoomSyncStateResult_ResultByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  void clearResult() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  RoomSyncState get state => $_getN(1);
  @$pb.TagNumber(2)
  set state(RoomSyncState value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasState() => $_has(1);
  @$pb.TagNumber(2)
  void clearState() => $_clearField(2);
  @$pb.TagNumber(2)
  RoomSyncState ensureState() => $_ensure(1);

  @$pb.TagNumber(3)
  RoomSyncStateUnavailable get unavailable => $_getN(2);
  @$pb.TagNumber(3)
  set unavailable(RoomSyncStateUnavailable value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasUnavailable() => $_has(2);
  @$pb.TagNumber(3)
  void clearUnavailable() => $_clearField(3);
  @$pb.TagNumber(3)
  RoomSyncStateUnavailable ensureUnavailable() => $_ensure(2);

  @$pb.TagNumber(4)
  RoomSyncStateRetry get retry => $_getN(3);
  @$pb.TagNumber(4)
  set retry(RoomSyncStateRetry value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasRetry() => $_has(3);
  @$pb.TagNumber(4)
  void clearRetry() => $_clearField(4);
  @$pb.TagNumber(4)
  RoomSyncStateRetry ensureRetry() => $_ensure(3);
}

class RoomSyncStateBatchResult extends $pb.GeneratedMessage {
  factory RoomSyncStateBatchResult({
    $core.Iterable<RoomSyncStateResult>? rooms,
  }) {
    final result = RoomSyncStateBatchResult._();
    if (rooms != null) result.rooms.addAll(rooms);
    return result;
  }

  RoomSyncStateBatchResult._();

  factory RoomSyncStateBatchResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateBatchResult()..mergeFromBuffer(data, registry);
  factory RoomSyncStateBatchResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomSyncStateBatchResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomSyncStateBatchResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomSyncStateBatchResult.$_createMessage)
    ..pPM<RoomSyncStateResult>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: RoomSyncStateResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateBatchResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomSyncStateBatchResult copyWith(
          void Function(RoomSyncStateBatchResult) updates) =>
      super.copyWith((message) => updates(message as RoomSyncStateBatchResult))
          as RoomSyncStateBatchResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomSyncStateBatchResult() / RoomSyncStateBatchResult.new instead')
  static RoomSyncStateBatchResult create() => RoomSyncStateBatchResult._();
  static $pb.GeneratedMessage $_createMessage() => RoomSyncStateBatchResult._();
  @$core.override
  RoomSyncStateBatchResult createEmptyInstance() =>
      RoomSyncStateBatchResult._();
  @$core.pragma('dart2js:noInline')
  static RoomSyncStateBatchResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomSyncStateBatchResult>(
          RoomSyncStateBatchResult.$_createMessage);
  static RoomSyncStateBatchResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<RoomSyncStateResult> get rooms => $_getList(0);
}

class AccountRoomChangesStart extends $pb.GeneratedMessage {
  factory AccountRoomChangesStart() => AccountRoomChangesStart._();

  AccountRoomChangesStart._();

  factory AccountRoomChangesStart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountRoomChangesStart()..mergeFromBuffer(data, registry);
  factory AccountRoomChangesStart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountRoomChangesStart()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccountRoomChangesStart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AccountRoomChangesStart.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountRoomChangesStart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountRoomChangesStart copyWith(
          void Function(AccountRoomChangesStart) updates) =>
      super.copyWith((message) => updates(message as AccountRoomChangesStart))
          as AccountRoomChangesStart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AccountRoomChangesStart() / AccountRoomChangesStart.new instead')
  static AccountRoomChangesStart create() => AccountRoomChangesStart._();
  static $pb.GeneratedMessage $_createMessage() => AccountRoomChangesStart._();
  @$core.override
  AccountRoomChangesStart createEmptyInstance() => AccountRoomChangesStart._();
  @$core.pragma('dart2js:noInline')
  static AccountRoomChangesStart getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AccountRoomChangesStart>(
          AccountRoomChangesStart.$_createMessage);
  static AccountRoomChangesStart? _defaultInstance;
}

class AccountRoomChangesReady extends $pb.GeneratedMessage {
  factory AccountRoomChangesReady({
    $core.List<$core.int>? connectionEpoch,
  }) {
    final result = AccountRoomChangesReady._();
    if (connectionEpoch != null) result.connectionEpoch = connectionEpoch;
    return result;
  }

  AccountRoomChangesReady._();

  factory AccountRoomChangesReady.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountRoomChangesReady()..mergeFromBuffer(data, registry);
  factory AccountRoomChangesReady.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountRoomChangesReady()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccountRoomChangesReady',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AccountRoomChangesReady.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'connectionEpoch', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountRoomChangesReady clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountRoomChangesReady copyWith(
          void Function(AccountRoomChangesReady) updates) =>
      super.copyWith((message) => updates(message as AccountRoomChangesReady))
          as AccountRoomChangesReady;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AccountRoomChangesReady() / AccountRoomChangesReady.new instead')
  static AccountRoomChangesReady create() => AccountRoomChangesReady._();
  static $pb.GeneratedMessage $_createMessage() => AccountRoomChangesReady._();
  @$core.override
  AccountRoomChangesReady createEmptyInstance() => AccountRoomChangesReady._();
  @$core.pragma('dart2js:noInline')
  static AccountRoomChangesReady getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AccountRoomChangesReady>(
          AccountRoomChangesReady.$_createMessage);
  static AccountRoomChangesReady? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get connectionEpoch => $_getN(0);
  @$pb.TagNumber(1)
  set connectionEpoch($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConnectionEpoch() => $_has(0);
  @$pb.TagNumber(1)
  void clearConnectionEpoch() => $_clearField(1);
}

class AccountRoomResyncRequired extends $pb.GeneratedMessage {
  factory AccountRoomResyncRequired({
    $core.List<$core.int>? connectionEpoch,
  }) {
    final result = AccountRoomResyncRequired._();
    if (connectionEpoch != null) result.connectionEpoch = connectionEpoch;
    return result;
  }

  AccountRoomResyncRequired._();

  factory AccountRoomResyncRequired.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountRoomResyncRequired()..mergeFromBuffer(data, registry);
  factory AccountRoomResyncRequired.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountRoomResyncRequired()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccountRoomResyncRequired',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AccountRoomResyncRequired.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'connectionEpoch', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountRoomResyncRequired clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountRoomResyncRequired copyWith(
          void Function(AccountRoomResyncRequired) updates) =>
      super.copyWith((message) => updates(message as AccountRoomResyncRequired))
          as AccountRoomResyncRequired;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AccountRoomResyncRequired() / AccountRoomResyncRequired.new instead')
  static AccountRoomResyncRequired create() => AccountRoomResyncRequired._();
  static $pb.GeneratedMessage $_createMessage() =>
      AccountRoomResyncRequired._();
  @$core.override
  AccountRoomResyncRequired createEmptyInstance() =>
      AccountRoomResyncRequired._();
  @$core.pragma('dart2js:noInline')
  static AccountRoomResyncRequired getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AccountRoomResyncRequired>(
          AccountRoomResyncRequired.$_createMessage);
  static AccountRoomResyncRequired? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get connectionEpoch => $_getN(0);
  @$pb.TagNumber(1)
  set connectionEpoch($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConnectionEpoch() => $_has(0);
  @$pb.TagNumber(1)
  void clearConnectionEpoch() => $_clearField(1);
}

class SnapshotViewerMembership extends $pb.GeneratedMessage {
  factory SnapshotViewerMembership({
    $fixnum.Int64? viewerMembershipRevision,
    $core.List<$core.int>? viewerMembershipSourceEventId,
    $core.bool? viewerIsMember,
  }) {
    final result = SnapshotViewerMembership._();
    if (viewerMembershipRevision != null)
      result.viewerMembershipRevision = viewerMembershipRevision;
    if (viewerMembershipSourceEventId != null)
      result.viewerMembershipSourceEventId = viewerMembershipSourceEventId;
    if (viewerIsMember != null) result.viewerIsMember = viewerIsMember;
    return result;
  }

  SnapshotViewerMembership._();

  factory SnapshotViewerMembership.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotViewerMembership()..mergeFromBuffer(data, registry);
  factory SnapshotViewerMembership.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotViewerMembership()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SnapshotViewerMembership',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SnapshotViewerMembership.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'viewerMembershipRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        2,
        _omitFieldNames ? '' : 'viewerMembershipSourceEventId',
        $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'viewerIsMember')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotViewerMembership clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotViewerMembership copyWith(
          void Function(SnapshotViewerMembership) updates) =>
      super.copyWith((message) => updates(message as SnapshotViewerMembership))
          as SnapshotViewerMembership;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SnapshotViewerMembership() / SnapshotViewerMembership.new instead')
  static SnapshotViewerMembership create() => SnapshotViewerMembership._();
  static $pb.GeneratedMessage $_createMessage() => SnapshotViewerMembership._();
  @$core.override
  SnapshotViewerMembership createEmptyInstance() =>
      SnapshotViewerMembership._();
  @$core.pragma('dart2js:noInline')
  static SnapshotViewerMembership getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SnapshotViewerMembership>(
          SnapshotViewerMembership.$_createMessage);
  static SnapshotViewerMembership? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get viewerMembershipRevision => $_getI64(0);
  @$pb.TagNumber(1)
  set viewerMembershipRevision($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasViewerMembershipRevision() => $_has(0);
  @$pb.TagNumber(1)
  void clearViewerMembershipRevision() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewerMembershipSourceEventId => $_getN(1);
  @$pb.TagNumber(2)
  set viewerMembershipSourceEventId($core.List<$core.int> value) =>
      $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewerMembershipSourceEventId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewerMembershipSourceEventId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get viewerIsMember => $_getBF(2);
  @$pb.TagNumber(3)
  set viewerIsMember($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasViewerIsMember() => $_has(2);
  @$pb.TagNumber(3)
  void clearViewerIsMember() => $_clearField(3);
}

class GroupCreatedPayload extends $pb.GeneratedMessage {
  factory GroupCreatedPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? ownerUserId,
    $core.String? title,
    GroupCapacityClass? capacityClass,
    $fixnum.Int64? membershipRevision,
    $fixnum.Int64? createdAtMs,
    SnapshotViewerMembership? snapshotViewer,
  }) {
    final result = GroupCreatedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (ownerUserId != null) result.ownerUserId = ownerUserId;
    if (title != null) result.title = title;
    if (capacityClass != null) result.capacityClass = capacityClass;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (createdAtMs != null) result.createdAtMs = createdAtMs;
    if (snapshotViewer != null) result.snapshotViewer = snapshotViewer;
    return result;
  }

  GroupCreatedPayload._();

  factory GroupCreatedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupCreatedPayload()..mergeFromBuffer(data, registry);
  factory GroupCreatedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupCreatedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupCreatedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupCreatedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'ownerUserId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aE<GroupCapacityClass>(4, _omitFieldNames ? '' : 'capacityClass',
        enumValues: GroupCapacityClass.values)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(6, _omitFieldNames ? '' : 'createdAtMs')
    ..aOM<SnapshotViewerMembership>(7, _omitFieldNames ? '' : 'snapshotViewer',
        subBuilder: SnapshotViewerMembership.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupCreatedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupCreatedPayload copyWith(void Function(GroupCreatedPayload) updates) =>
      super.copyWith((message) => updates(message as GroupCreatedPayload))
          as GroupCreatedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GroupCreatedPayload() / GroupCreatedPayload.new instead')
  static GroupCreatedPayload create() => GroupCreatedPayload._();
  static $pb.GeneratedMessage $_createMessage() => GroupCreatedPayload._();
  @$core.override
  GroupCreatedPayload createEmptyInstance() => GroupCreatedPayload._();
  @$core.pragma('dart2js:noInline')
  static GroupCreatedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupCreatedPayload>(
          GroupCreatedPayload.$_createMessage);
  static GroupCreatedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get ownerUserId => $_getN(1);
  @$pb.TagNumber(2)
  set ownerUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOwnerUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearOwnerUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => $_clearField(3);

  @$pb.TagNumber(4)
  GroupCapacityClass get capacityClass => $_getN(3);
  @$pb.TagNumber(4)
  set capacityClass(GroupCapacityClass value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCapacityClass() => $_has(3);
  @$pb.TagNumber(4)
  void clearCapacityClass() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get membershipRevision => $_getI64(4);
  @$pb.TagNumber(5)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMembershipRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearMembershipRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get createdAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set createdAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAtMs() => $_clearField(6);

  @$pb.TagNumber(7)
  SnapshotViewerMembership get snapshotViewer => $_getN(6);
  @$pb.TagNumber(7)
  set snapshotViewer(SnapshotViewerMembership value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasSnapshotViewer() => $_has(6);
  @$pb.TagNumber(7)
  void clearSnapshotViewer() => $_clearField(7);
  @$pb.TagNumber(7)
  SnapshotViewerMembership ensureSnapshotViewer() => $_ensure(6);
}

class GroupMembershipChangedPayload extends $pb.GeneratedMessage {
  factory GroupMembershipChangedPayload({
    $core.List<$core.int>? roomId,
    MembershipChangeAction? action,
    $core.List<$core.int>? targetUserId,
    $fixnum.Int64? membershipRevision,
    $core.List<$core.int>? ownerUserId,
    $core.String? title,
    GroupCapacityClass? capacityClass,
    $fixnum.Int64? createdAtMs,
    $fixnum.Int64? roomSequence,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? serverCreatedAtMs,
    $core.String? moderationReasonCode,
    SnapshotViewerMembership? snapshotViewer,
  }) {
    final result = GroupMembershipChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (action != null) result.action = action;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (ownerUserId != null) result.ownerUserId = ownerUserId;
    if (title != null) result.title = title;
    if (capacityClass != null) result.capacityClass = capacityClass;
    if (createdAtMs != null) result.createdAtMs = createdAtMs;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    if (moderationReasonCode != null)
      result.moderationReasonCode = moderationReasonCode;
    if (snapshotViewer != null) result.snapshotViewer = snapshotViewer;
    return result;
  }

  GroupMembershipChangedPayload._();

  factory GroupMembershipChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMembershipChangedPayload()..mergeFromBuffer(data, registry);
  factory GroupMembershipChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMembershipChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupMembershipChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupMembershipChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<MembershipChangeAction>(2, _omitFieldNames ? '' : 'action',
        enumValues: MembershipChangeAction.values)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'ownerUserId', $pb.PbFieldType.OY)
    ..aOS(6, _omitFieldNames ? '' : 'title')
    ..aE<GroupCapacityClass>(7, _omitFieldNames ? '' : 'capacityClass',
        enumValues: GroupCapacityClass.values)
    ..aInt64(8, _omitFieldNames ? '' : 'createdAtMs')
    ..a<$fixnum.Int64>(
        9, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        10, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..aInt64(11, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..aOS(12, _omitFieldNames ? '' : 'moderationReasonCode')
    ..aOM<SnapshotViewerMembership>(13, _omitFieldNames ? '' : 'snapshotViewer',
        subBuilder: SnapshotViewerMembership.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMembershipChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMembershipChangedPayload copyWith(
          void Function(GroupMembershipChangedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as GroupMembershipChangedPayload))
          as GroupMembershipChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupMembershipChangedPayload() / GroupMembershipChangedPayload.new instead')
  static GroupMembershipChangedPayload create() =>
      GroupMembershipChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      GroupMembershipChangedPayload._();
  @$core.override
  GroupMembershipChangedPayload createEmptyInstance() =>
      GroupMembershipChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static GroupMembershipChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupMembershipChangedPayload>(
          GroupMembershipChangedPayload.$_createMessage);
  static GroupMembershipChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  MembershipChangeAction get action => $_getN(1);
  @$pb.TagNumber(2)
  set action(MembershipChangeAction value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAction() => $_has(1);
  @$pb.TagNumber(2)
  void clearAction() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get targetUserId => $_getN(2);
  @$pb.TagNumber(3)
  set targetUserId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTargetUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearTargetUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get membershipRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMembershipRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMembershipRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get ownerUserId => $_getN(4);
  @$pb.TagNumber(5)
  set ownerUserId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasOwnerUserId() => $_has(4);
  @$pb.TagNumber(5)
  void clearOwnerUserId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get title => $_getSZ(5);
  @$pb.TagNumber(6)
  set title($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTitle() => $_has(5);
  @$pb.TagNumber(6)
  void clearTitle() => $_clearField(6);

  @$pb.TagNumber(7)
  GroupCapacityClass get capacityClass => $_getN(6);
  @$pb.TagNumber(7)
  set capacityClass(GroupCapacityClass value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasCapacityClass() => $_has(6);
  @$pb.TagNumber(7)
  void clearCapacityClass() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get createdAtMs => $_getI64(7);
  @$pb.TagNumber(8)
  set createdAtMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasCreatedAtMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearCreatedAtMs() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get roomSequence => $_getI64(8);
  @$pb.TagNumber(9)
  set roomSequence($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRoomSequence() => $_has(8);
  @$pb.TagNumber(9)
  void clearRoomSequence() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.List<$core.int> get actorUserId => $_getN(9);
  @$pb.TagNumber(10)
  set actorUserId($core.List<$core.int> value) => $_setBytes(9, value);
  @$pb.TagNumber(10)
  $core.bool hasActorUserId() => $_has(9);
  @$pb.TagNumber(10)
  void clearActorUserId() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(10);
  @$pb.TagNumber(11)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasServerCreatedAtMs() => $_has(10);
  @$pb.TagNumber(11)
  void clearServerCreatedAtMs() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.String get moderationReasonCode => $_getSZ(11);
  @$pb.TagNumber(12)
  set moderationReasonCode($core.String value) => $_setString(11, value);
  @$pb.TagNumber(12)
  $core.bool hasModerationReasonCode() => $_has(11);
  @$pb.TagNumber(12)
  void clearModerationReasonCode() => $_clearField(12);

  @$pb.TagNumber(13)
  SnapshotViewerMembership get snapshotViewer => $_getN(12);
  @$pb.TagNumber(13)
  set snapshotViewer(SnapshotViewerMembership value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasSnapshotViewer() => $_has(12);
  @$pb.TagNumber(13)
  void clearSnapshotViewer() => $_clearField(13);
  @$pb.TagNumber(13)
  SnapshotViewerMembership ensureSnapshotViewer() => $_ensure(12);
}

class GroupOwnershipTransferredPayload extends $pb.GeneratedMessage {
  factory GroupOwnershipTransferredPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? actorUserId,
    $core.List<$core.int>? previousOwnerUserId,
    $core.List<$core.int>? ownerUserId,
    $fixnum.Int64? membershipRevision,
    $core.String? title,
    GroupCapacityClass? capacityClass,
    $fixnum.Int64? createdAtMs,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
    SnapshotViewerMembership? snapshotViewer,
  }) {
    final result = GroupOwnershipTransferredPayload._();
    if (roomId != null) result.roomId = roomId;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (previousOwnerUserId != null)
      result.previousOwnerUserId = previousOwnerUserId;
    if (ownerUserId != null) result.ownerUserId = ownerUserId;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (title != null) result.title = title;
    if (capacityClass != null) result.capacityClass = capacityClass;
    if (createdAtMs != null) result.createdAtMs = createdAtMs;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    if (snapshotViewer != null) result.snapshotViewer = snapshotViewer;
    return result;
  }

  GroupOwnershipTransferredPayload._();

  factory GroupOwnershipTransferredPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupOwnershipTransferredPayload()..mergeFromBuffer(data, registry);
  factory GroupOwnershipTransferredPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupOwnershipTransferredPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupOwnershipTransferredPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupOwnershipTransferredPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'previousOwnerUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'ownerUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(6, _omitFieldNames ? '' : 'title')
    ..aE<GroupCapacityClass>(7, _omitFieldNames ? '' : 'capacityClass',
        enumValues: GroupCapacityClass.values)
    ..aInt64(8, _omitFieldNames ? '' : 'createdAtMs')
    ..a<$fixnum.Int64>(
        9, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(10, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..aOM<SnapshotViewerMembership>(11, _omitFieldNames ? '' : 'snapshotViewer',
        subBuilder: SnapshotViewerMembership.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupOwnershipTransferredPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupOwnershipTransferredPayload copyWith(
          void Function(GroupOwnershipTransferredPayload) updates) =>
      super.copyWith(
              (message) => updates(message as GroupOwnershipTransferredPayload))
          as GroupOwnershipTransferredPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupOwnershipTransferredPayload() / GroupOwnershipTransferredPayload.new instead')
  static GroupOwnershipTransferredPayload create() =>
      GroupOwnershipTransferredPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      GroupOwnershipTransferredPayload._();
  @$core.override
  GroupOwnershipTransferredPayload createEmptyInstance() =>
      GroupOwnershipTransferredPayload._();
  @$core.pragma('dart2js:noInline')
  static GroupOwnershipTransferredPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupOwnershipTransferredPayload>(
          GroupOwnershipTransferredPayload.$_createMessage);
  static GroupOwnershipTransferredPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get actorUserId => $_getN(1);
  @$pb.TagNumber(2)
  set actorUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasActorUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearActorUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get previousOwnerUserId => $_getN(2);
  @$pb.TagNumber(3)
  set previousOwnerUserId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPreviousOwnerUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearPreviousOwnerUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get ownerUserId => $_getN(3);
  @$pb.TagNumber(4)
  set ownerUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOwnerUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearOwnerUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get membershipRevision => $_getI64(4);
  @$pb.TagNumber(5)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMembershipRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearMembershipRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get title => $_getSZ(5);
  @$pb.TagNumber(6)
  set title($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTitle() => $_has(5);
  @$pb.TagNumber(6)
  void clearTitle() => $_clearField(6);

  @$pb.TagNumber(7)
  GroupCapacityClass get capacityClass => $_getN(6);
  @$pb.TagNumber(7)
  set capacityClass(GroupCapacityClass value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasCapacityClass() => $_has(6);
  @$pb.TagNumber(7)
  void clearCapacityClass() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get createdAtMs => $_getI64(7);
  @$pb.TagNumber(8)
  set createdAtMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasCreatedAtMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearCreatedAtMs() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get roomSequence => $_getI64(8);
  @$pb.TagNumber(9)
  set roomSequence($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRoomSequence() => $_has(8);
  @$pb.TagNumber(9)
  void clearRoomSequence() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(9);
  @$pb.TagNumber(10)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasServerCreatedAtMs() => $_has(9);
  @$pb.TagNumber(10)
  void clearServerCreatedAtMs() => $_clearField(10);

  @$pb.TagNumber(11)
  SnapshotViewerMembership get snapshotViewer => $_getN(10);
  @$pb.TagNumber(11)
  set snapshotViewer(SnapshotViewerMembership value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasSnapshotViewer() => $_has(10);
  @$pb.TagNumber(11)
  void clearSnapshotViewer() => $_clearField(11);
  @$pb.TagNumber(11)
  SnapshotViewerMembership ensureSnapshotViewer() => $_ensure(10);
}

class GroupDissolvedPayload extends $pb.GeneratedMessage {
  factory GroupDissolvedPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? actorUserId,
    $core.List<$core.int>? previousOwnerUserId,
    $core.List<$core.int>? ownerUserId,
    $fixnum.Int64? membershipRevision,
    $core.String? title,
    GroupCapacityClass? capacityClass,
    $fixnum.Int64? createdAtMs,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
    SnapshotViewerMembership? snapshotViewer,
  }) {
    final result = GroupDissolvedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (previousOwnerUserId != null)
      result.previousOwnerUserId = previousOwnerUserId;
    if (ownerUserId != null) result.ownerUserId = ownerUserId;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (title != null) result.title = title;
    if (capacityClass != null) result.capacityClass = capacityClass;
    if (createdAtMs != null) result.createdAtMs = createdAtMs;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    if (snapshotViewer != null) result.snapshotViewer = snapshotViewer;
    return result;
  }

  GroupDissolvedPayload._();

  factory GroupDissolvedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupDissolvedPayload()..mergeFromBuffer(data, registry);
  factory GroupDissolvedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupDissolvedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupDissolvedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupDissolvedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'previousOwnerUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'ownerUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(6, _omitFieldNames ? '' : 'title')
    ..aE<GroupCapacityClass>(7, _omitFieldNames ? '' : 'capacityClass',
        enumValues: GroupCapacityClass.values)
    ..aInt64(8, _omitFieldNames ? '' : 'createdAtMs')
    ..a<$fixnum.Int64>(
        9, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(10, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..aOM<SnapshotViewerMembership>(11, _omitFieldNames ? '' : 'snapshotViewer',
        subBuilder: SnapshotViewerMembership.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupDissolvedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupDissolvedPayload copyWith(
          void Function(GroupDissolvedPayload) updates) =>
      super.copyWith((message) => updates(message as GroupDissolvedPayload))
          as GroupDissolvedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupDissolvedPayload() / GroupDissolvedPayload.new instead')
  static GroupDissolvedPayload create() => GroupDissolvedPayload._();
  static $pb.GeneratedMessage $_createMessage() => GroupDissolvedPayload._();
  @$core.override
  GroupDissolvedPayload createEmptyInstance() => GroupDissolvedPayload._();
  @$core.pragma('dart2js:noInline')
  static GroupDissolvedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupDissolvedPayload>(
          GroupDissolvedPayload.$_createMessage);
  static GroupDissolvedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get actorUserId => $_getN(1);
  @$pb.TagNumber(2)
  set actorUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasActorUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearActorUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get previousOwnerUserId => $_getN(2);
  @$pb.TagNumber(3)
  set previousOwnerUserId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPreviousOwnerUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearPreviousOwnerUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get ownerUserId => $_getN(3);
  @$pb.TagNumber(4)
  set ownerUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOwnerUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearOwnerUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get membershipRevision => $_getI64(4);
  @$pb.TagNumber(5)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMembershipRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearMembershipRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get title => $_getSZ(5);
  @$pb.TagNumber(6)
  set title($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTitle() => $_has(5);
  @$pb.TagNumber(6)
  void clearTitle() => $_clearField(6);

  @$pb.TagNumber(7)
  GroupCapacityClass get capacityClass => $_getN(6);
  @$pb.TagNumber(7)
  set capacityClass(GroupCapacityClass value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasCapacityClass() => $_has(6);
  @$pb.TagNumber(7)
  void clearCapacityClass() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get createdAtMs => $_getI64(7);
  @$pb.TagNumber(8)
  set createdAtMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasCreatedAtMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearCreatedAtMs() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get roomSequence => $_getI64(8);
  @$pb.TagNumber(9)
  set roomSequence($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRoomSequence() => $_has(8);
  @$pb.TagNumber(9)
  void clearRoomSequence() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(9);
  @$pb.TagNumber(10)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasServerCreatedAtMs() => $_has(9);
  @$pb.TagNumber(10)
  void clearServerCreatedAtMs() => $_clearField(10);

  @$pb.TagNumber(11)
  SnapshotViewerMembership get snapshotViewer => $_getN(10);
  @$pb.TagNumber(11)
  set snapshotViewer(SnapshotViewerMembership value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasSnapshotViewer() => $_has(10);
  @$pb.TagNumber(11)
  void clearSnapshotViewer() => $_clearField(11);
  @$pb.TagNumber(11)
  SnapshotViewerMembership ensureSnapshotViewer() => $_ensure(10);
}

class RoomMessageAcceptedPayload extends $pb.GeneratedMessage {
  factory RoomMessageAcceptedPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? timelineSequence,
    $fixnum.Int64? messageRevision,
    $core.List<$core.int>? senderUserId,
    $core.String? text,
    $core.Iterable<$core.List<$core.int>>? mediaIds,
    $core.Iterable<MediaPresentation>? mediaPresentations,
    $core.Iterable<$core.List<$core.int>>? mentionUserIds,
    $core.bool? mentionsEveryone,
    $core.Iterable<MessageEntity>? entities,
    $core.List<$core.int>? replyToMessageId,
    $core.List<$core.int>? forwardedFromMessageId,
    $core.List<$core.int>? forwardedFromUserId,
    $fixnum.Int64? serverCreatedAtMs,
    $core.bool? isWithdrawn,
    CallRecord? callRecord,
  }) {
    final result = RoomMessageAcceptedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (timelineSequence != null) result.timelineSequence = timelineSequence;
    if (messageRevision != null) result.messageRevision = messageRevision;
    if (senderUserId != null) result.senderUserId = senderUserId;
    if (text != null) result.text = text;
    if (mediaIds != null) result.mediaIds.addAll(mediaIds);
    if (mediaPresentations != null)
      result.mediaPresentations.addAll(mediaPresentations);
    if (mentionUserIds != null) result.mentionUserIds.addAll(mentionUserIds);
    if (mentionsEveryone != null) result.mentionsEveryone = mentionsEveryone;
    if (entities != null) result.entities.addAll(entities);
    if (replyToMessageId != null) result.replyToMessageId = replyToMessageId;
    if (forwardedFromMessageId != null)
      result.forwardedFromMessageId = forwardedFromMessageId;
    if (forwardedFromUserId != null)
      result.forwardedFromUserId = forwardedFromUserId;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    if (isWithdrawn != null) result.isWithdrawn = isWithdrawn;
    if (callRecord != null) result.callRecord = callRecord;
    return result;
  }

  RoomMessageAcceptedPayload._();

  factory RoomMessageAcceptedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageAcceptedPayload()..mergeFromBuffer(data, registry);
  factory RoomMessageAcceptedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageAcceptedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMessageAcceptedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMessageAcceptedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'timelineSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'messageRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'senderUserId', $pb.PbFieldType.OY)
    ..aOS(7, _omitFieldNames ? '' : 'text')
    ..p<$core.List<$core.int>>(
        8, _omitFieldNames ? '' : 'mediaIds', $pb.PbFieldType.PY)
    ..pPM<MediaPresentation>(9, _omitFieldNames ? '' : 'mediaPresentations',
        subBuilder: MediaPresentation.$_createMessage)
    ..p<$core.List<$core.int>>(
        10, _omitFieldNames ? '' : 'mentionUserIds', $pb.PbFieldType.PY)
    ..aOB(11, _omitFieldNames ? '' : 'mentionsEveryone')
    ..pPM<MessageEntity>(12, _omitFieldNames ? '' : 'entities',
        subBuilder: MessageEntity.$_createMessage)
    ..a<$core.List<$core.int>>(
        13, _omitFieldNames ? '' : 'replyToMessageId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        14, _omitFieldNames ? '' : 'forwardedFromMessageId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        15, _omitFieldNames ? '' : 'forwardedFromUserId', $pb.PbFieldType.OY)
    ..aInt64(16, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..aOB(17, _omitFieldNames ? '' : 'isWithdrawn')
    ..aOM<CallRecord>(18, _omitFieldNames ? '' : 'callRecord',
        subBuilder: CallRecord.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageAcceptedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageAcceptedPayload copyWith(
          void Function(RoomMessageAcceptedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomMessageAcceptedPayload))
          as RoomMessageAcceptedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomMessageAcceptedPayload() / RoomMessageAcceptedPayload.new instead')
  static RoomMessageAcceptedPayload create() => RoomMessageAcceptedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomMessageAcceptedPayload._();
  @$core.override
  RoomMessageAcceptedPayload createEmptyInstance() =>
      RoomMessageAcceptedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomMessageAcceptedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMessageAcceptedPayload>(
          RoomMessageAcceptedPayload.$_createMessage);
  static RoomMessageAcceptedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get roomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set roomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get timelineSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set timelineSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTimelineSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearTimelineSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get messageRevision => $_getI64(4);
  @$pb.TagNumber(5)
  set messageRevision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMessageRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearMessageRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.List<$core.int> get senderUserId => $_getN(5);
  @$pb.TagNumber(6)
  set senderUserId($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSenderUserId() => $_has(5);
  @$pb.TagNumber(6)
  void clearSenderUserId() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get text => $_getSZ(6);
  @$pb.TagNumber(7)
  set text($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasText() => $_has(6);
  @$pb.TagNumber(7)
  void clearText() => $_clearField(7);

  @$pb.TagNumber(8)
  $pb.PbList<$core.List<$core.int>> get mediaIds => $_getList(7);

  @$pb.TagNumber(9)
  $pb.PbList<MediaPresentation> get mediaPresentations => $_getList(8);

  @$pb.TagNumber(10)
  $pb.PbList<$core.List<$core.int>> get mentionUserIds => $_getList(9);

  @$pb.TagNumber(11)
  $core.bool get mentionsEveryone => $_getBF(10);
  @$pb.TagNumber(11)
  set mentionsEveryone($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasMentionsEveryone() => $_has(10);
  @$pb.TagNumber(11)
  void clearMentionsEveryone() => $_clearField(11);

  @$pb.TagNumber(12)
  $pb.PbList<MessageEntity> get entities => $_getList(11);

  @$pb.TagNumber(13)
  $core.List<$core.int> get replyToMessageId => $_getN(12);
  @$pb.TagNumber(13)
  set replyToMessageId($core.List<$core.int> value) => $_setBytes(12, value);
  @$pb.TagNumber(13)
  $core.bool hasReplyToMessageId() => $_has(12);
  @$pb.TagNumber(13)
  void clearReplyToMessageId() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.List<$core.int> get forwardedFromMessageId => $_getN(13);
  @$pb.TagNumber(14)
  set forwardedFromMessageId($core.List<$core.int> value) =>
      $_setBytes(13, value);
  @$pb.TagNumber(14)
  $core.bool hasForwardedFromMessageId() => $_has(13);
  @$pb.TagNumber(14)
  void clearForwardedFromMessageId() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.List<$core.int> get forwardedFromUserId => $_getN(14);
  @$pb.TagNumber(15)
  set forwardedFromUserId($core.List<$core.int> value) => $_setBytes(14, value);
  @$pb.TagNumber(15)
  $core.bool hasForwardedFromUserId() => $_has(14);
  @$pb.TagNumber(15)
  void clearForwardedFromUserId() => $_clearField(15);

  @$pb.TagNumber(16)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(15);
  @$pb.TagNumber(16)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(15, value);
  @$pb.TagNumber(16)
  $core.bool hasServerCreatedAtMs() => $_has(15);
  @$pb.TagNumber(16)
  void clearServerCreatedAtMs() => $_clearField(16);

  @$pb.TagNumber(17)
  $core.bool get isWithdrawn => $_getBF(16);
  @$pb.TagNumber(17)
  set isWithdrawn($core.bool value) => $_setBool(16, value);
  @$pb.TagNumber(17)
  $core.bool hasIsWithdrawn() => $_has(16);
  @$pb.TagNumber(17)
  void clearIsWithdrawn() => $_clearField(17);

  @$pb.TagNumber(18)
  CallRecord get callRecord => $_getN(17);
  @$pb.TagNumber(18)
  set callRecord(CallRecord value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasCallRecord() => $_has(17);
  @$pb.TagNumber(18)
  void clearCallRecord() => $_clearField(18);
  @$pb.TagNumber(18)
  CallRecord ensureCallRecord() => $_ensure(17);
}

class RoomMessageEditReplacement extends $pb.GeneratedMessage {
  factory RoomMessageEditReplacement({
    $core.int? schemaVersion,
    $core.List<$core.int>? acceptedEventId,
    $fixnum.Int64? acceptedMembershipRevision,
    RoomMessageAcceptedPayload? state,
  }) {
    final result = RoomMessageEditReplacement._();
    if (schemaVersion != null) result.schemaVersion = schemaVersion;
    if (acceptedEventId != null) result.acceptedEventId = acceptedEventId;
    if (acceptedMembershipRevision != null)
      result.acceptedMembershipRevision = acceptedMembershipRevision;
    if (state != null) result.state = state;
    return result;
  }

  RoomMessageEditReplacement._();

  factory RoomMessageEditReplacement.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageEditReplacement()..mergeFromBuffer(data, registry);
  factory RoomMessageEditReplacement.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageEditReplacement()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMessageEditReplacement',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMessageEditReplacement.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'schemaVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'acceptedEventId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'acceptedMembershipRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<RoomMessageAcceptedPayload>(4, _omitFieldNames ? '' : 'state',
        subBuilder: RoomMessageAcceptedPayload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageEditReplacement clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageEditReplacement copyWith(
          void Function(RoomMessageEditReplacement) updates) =>
      super.copyWith(
              (message) => updates(message as RoomMessageEditReplacement))
          as RoomMessageEditReplacement;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomMessageEditReplacement() / RoomMessageEditReplacement.new instead')
  static RoomMessageEditReplacement create() => RoomMessageEditReplacement._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomMessageEditReplacement._();
  @$core.override
  RoomMessageEditReplacement createEmptyInstance() =>
      RoomMessageEditReplacement._();
  @$core.pragma('dart2js:noInline')
  static RoomMessageEditReplacement getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMessageEditReplacement>(
          RoomMessageEditReplacement.$_createMessage);
  static RoomMessageEditReplacement? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get schemaVersion => $_getIZ(0);
  @$pb.TagNumber(1)
  set schemaVersion($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSchemaVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearSchemaVersion() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get acceptedEventId => $_getN(1);
  @$pb.TagNumber(2)
  set acceptedEventId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAcceptedEventId() => $_has(1);
  @$pb.TagNumber(2)
  void clearAcceptedEventId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get acceptedMembershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set acceptedMembershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAcceptedMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearAcceptedMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  RoomMessageAcceptedPayload get state => $_getN(3);
  @$pb.TagNumber(4)
  set state(RoomMessageAcceptedPayload value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasState() => $_has(3);
  @$pb.TagNumber(4)
  void clearState() => $_clearField(4);
  @$pb.TagNumber(4)
  RoomMessageAcceptedPayload ensureState() => $_ensure(3);
}

class RoomMessageEditedPayload extends $pb.GeneratedMessage {
  factory RoomMessageEditedPayload({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? roomSequence,
    $core.List<$core.int>? messageId,
    $fixnum.Int64? messageRevision,
    $core.String? text,
    $core.Iterable<MessageEntity>? entities,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? serverCreatedAtMs,
    RoomMessageEditReplacement? replacement,
  }) {
    final result = RoomMessageEditedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (messageId != null) result.messageId = messageId;
    if (messageRevision != null) result.messageRevision = messageRevision;
    if (text != null) result.text = text;
    if (entities != null) result.entities.addAll(entities);
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    if (replacement != null) result.replacement = replacement;
    return result;
  }

  RoomMessageEditedPayload._();

  factory RoomMessageEditedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageEditedPayload()..mergeFromBuffer(data, registry);
  factory RoomMessageEditedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageEditedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMessageEditedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMessageEditedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'messageRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(5, _omitFieldNames ? '' : 'text')
    ..pPM<MessageEntity>(6, _omitFieldNames ? '' : 'entities',
        subBuilder: MessageEntity.$_createMessage)
    ..a<$core.List<$core.int>>(
        7, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..aInt64(8, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..aOM<RoomMessageEditReplacement>(9, _omitFieldNames ? '' : 'replacement',
        subBuilder: RoomMessageEditReplacement.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageEditedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageEditedPayload copyWith(
          void Function(RoomMessageEditedPayload) updates) =>
      super.copyWith((message) => updates(message as RoomMessageEditedPayload))
          as RoomMessageEditedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomMessageEditedPayload() / RoomMessageEditedPayload.new instead')
  static RoomMessageEditedPayload create() => RoomMessageEditedPayload._();
  static $pb.GeneratedMessage $_createMessage() => RoomMessageEditedPayload._();
  @$core.override
  RoomMessageEditedPayload createEmptyInstance() =>
      RoomMessageEditedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomMessageEditedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMessageEditedPayload>(
          RoomMessageEditedPayload.$_createMessage);
  static RoomMessageEditedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get roomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set roomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get messageId => $_getN(2);
  @$pb.TagNumber(3)
  set messageId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get messageRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set messageRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessageRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessageRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get text => $_getSZ(4);
  @$pb.TagNumber(5)
  set text($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasText() => $_has(4);
  @$pb.TagNumber(5)
  void clearText() => $_clearField(5);

  @$pb.TagNumber(6)
  $pb.PbList<MessageEntity> get entities => $_getList(5);

  @$pb.TagNumber(7)
  $core.List<$core.int> get actorUserId => $_getN(6);
  @$pb.TagNumber(7)
  set actorUserId($core.List<$core.int> value) => $_setBytes(6, value);
  @$pb.TagNumber(7)
  $core.bool hasActorUserId() => $_has(6);
  @$pb.TagNumber(7)
  void clearActorUserId() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(7);
  @$pb.TagNumber(8)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasServerCreatedAtMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearServerCreatedAtMs() => $_clearField(8);

  @$pb.TagNumber(9)
  RoomMessageEditReplacement get replacement => $_getN(8);
  @$pb.TagNumber(9)
  set replacement(RoomMessageEditReplacement value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasReplacement() => $_has(8);
  @$pb.TagNumber(9)
  void clearReplacement() => $_clearField(9);
  @$pb.TagNumber(9)
  RoomMessageEditReplacement ensureReplacement() => $_ensure(8);
}

class RoomMessageTombstonePayload extends $pb.GeneratedMessage {
  factory RoomMessageTombstonePayload({
    RoomMessageTombstoneKind? kind,
    $core.List<$core.int>? roomId,
    $fixnum.Int64? roomSequence,
    $core.List<$core.int>? messageId,
    $fixnum.Int64? messageRevision,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomMessageTombstonePayload._();
    if (kind != null) result.kind = kind;
    if (roomId != null) result.roomId = roomId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (messageId != null) result.messageId = messageId;
    if (messageRevision != null) result.messageRevision = messageRevision;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomMessageTombstonePayload._();

  factory RoomMessageTombstonePayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageTombstonePayload()..mergeFromBuffer(data, registry);
  factory RoomMessageTombstonePayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMessageTombstonePayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMessageTombstonePayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMessageTombstonePayload.$_createMessage)
    ..aE<RoomMessageTombstoneKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: RoomMessageTombstoneKind.values)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'messageRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..aInt64(7, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageTombstonePayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMessageTombstonePayload copyWith(
          void Function(RoomMessageTombstonePayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomMessageTombstonePayload))
          as RoomMessageTombstonePayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomMessageTombstonePayload() / RoomMessageTombstonePayload.new instead')
  static RoomMessageTombstonePayload create() =>
      RoomMessageTombstonePayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomMessageTombstonePayload._();
  @$core.override
  RoomMessageTombstonePayload createEmptyInstance() =>
      RoomMessageTombstonePayload._();
  @$core.pragma('dart2js:noInline')
  static RoomMessageTombstonePayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMessageTombstonePayload>(
          RoomMessageTombstonePayload.$_createMessage);
  static RoomMessageTombstonePayload? _defaultInstance;

  @$pb.TagNumber(1)
  RoomMessageTombstoneKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(RoomMessageTombstoneKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get roomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set roomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get messageId => $_getN(3);
  @$pb.TagNumber(4)
  set messageId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessageId() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessageId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get messageRevision => $_getI64(4);
  @$pb.TagNumber(5)
  set messageRevision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMessageRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearMessageRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.List<$core.int> get actorUserId => $_getN(5);
  @$pb.TagNumber(6)
  set actorUserId($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasActorUserId() => $_has(5);
  @$pb.TagNumber(6)
  void clearActorUserId() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(6);
  @$pb.TagNumber(7)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasServerCreatedAtMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearServerCreatedAtMs() => $_clearField(7);
}

class RoomMemberMutedPayload extends $pb.GeneratedMessage {
  factory RoomMemberMutedPayload({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? roomSequence,
    $core.List<$core.int>? actorUserId,
    $core.List<$core.int>? targetUserId,
    $fixnum.Int64? muteUntilMs,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomMemberMutedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (muteUntilMs != null) result.muteUntilMs = muteUntilMs;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomMemberMutedPayload._();

  factory RoomMemberMutedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMemberMutedPayload()..mergeFromBuffer(data, registry);
  factory RoomMemberMutedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMemberMutedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMemberMutedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMemberMutedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aInt64(5, _omitFieldNames ? '' : 'muteUntilMs')
    ..aInt64(6, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMemberMutedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMemberMutedPayload copyWith(
          void Function(RoomMemberMutedPayload) updates) =>
      super.copyWith((message) => updates(message as RoomMemberMutedPayload))
          as RoomMemberMutedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomMemberMutedPayload() / RoomMemberMutedPayload.new instead')
  static RoomMemberMutedPayload create() => RoomMemberMutedPayload._();
  static $pb.GeneratedMessage $_createMessage() => RoomMemberMutedPayload._();
  @$core.override
  RoomMemberMutedPayload createEmptyInstance() => RoomMemberMutedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomMemberMutedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMemberMutedPayload>(
          RoomMemberMutedPayload.$_createMessage);
  static RoomMemberMutedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get roomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set roomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get actorUserId => $_getN(2);
  @$pb.TagNumber(3)
  set actorUserId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasActorUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearActorUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get targetUserId => $_getN(3);
  @$pb.TagNumber(4)
  set targetUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTargetUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearTargetUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get muteUntilMs => $_getI64(4);
  @$pb.TagNumber(5)
  set muteUntilMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMuteUntilMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearMuteUntilMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServerCreatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearServerCreatedAtMs() => $_clearField(6);
}

class RoomFreezeChangedPayload extends $pb.GeneratedMessage {
  factory RoomFreezeChangedPayload({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? roomSequence,
    $core.bool? isFrozen_3,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomFreezeChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (isFrozen_3 != null) result.isFrozen_3 = isFrozen_3;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomFreezeChangedPayload._();

  factory RoomFreezeChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomFreezeChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomFreezeChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomFreezeChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomFreezeChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomFreezeChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(3, _omitFieldNames ? '' : 'isFrozen')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..aInt64(5, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomFreezeChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomFreezeChangedPayload copyWith(
          void Function(RoomFreezeChangedPayload) updates) =>
      super.copyWith((message) => updates(message as RoomFreezeChangedPayload))
          as RoomFreezeChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomFreezeChangedPayload() / RoomFreezeChangedPayload.new instead')
  static RoomFreezeChangedPayload create() => RoomFreezeChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() => RoomFreezeChangedPayload._();
  @$core.override
  RoomFreezeChangedPayload createEmptyInstance() =>
      RoomFreezeChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomFreezeChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomFreezeChangedPayload>(
          RoomFreezeChangedPayload.$_createMessage);
  static RoomFreezeChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get roomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set roomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isFrozen_3 => $_getBF(2);
  @$pb.TagNumber(3)
  set isFrozen_3($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsFrozen_3() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsFrozen_3() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get actorUserId => $_getN(3);
  @$pb.TagNumber(4)
  set actorUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasActorUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearActorUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasServerCreatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearServerCreatedAtMs() => $_clearField(5);
}

class RoomPinnedMessageChangedPayload extends $pb.GeneratedMessage {
  factory RoomPinnedMessageChangedPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $core.bool? isPinned,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomPinnedMessageChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (isPinned != null) result.isPinned = isPinned;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomPinnedMessageChangedPayload._();

  factory RoomPinnedMessageChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomPinnedMessageChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomPinnedMessageChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomPinnedMessageChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomPinnedMessageChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomPinnedMessageChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'isPinned')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(6, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomPinnedMessageChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomPinnedMessageChangedPayload copyWith(
          void Function(RoomPinnedMessageChangedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomPinnedMessageChangedPayload))
          as RoomPinnedMessageChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomPinnedMessageChangedPayload() / RoomPinnedMessageChangedPayload.new instead')
  static RoomPinnedMessageChangedPayload create() =>
      RoomPinnedMessageChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomPinnedMessageChangedPayload._();
  @$core.override
  RoomPinnedMessageChangedPayload createEmptyInstance() =>
      RoomPinnedMessageChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomPinnedMessageChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomPinnedMessageChangedPayload>(
          RoomPinnedMessageChangedPayload.$_createMessage);
  static RoomPinnedMessageChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isPinned => $_getBF(2);
  @$pb.TagNumber(3)
  set isPinned($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsPinned() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsPinned() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get actorUserId => $_getN(3);
  @$pb.TagNumber(4)
  set actorUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasActorUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearActorUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get roomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set roomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomSequence() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServerCreatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearServerCreatedAtMs() => $_clearField(6);
}

class RoomAnnouncementChangedPayload extends $pb.GeneratedMessage {
  factory RoomAnnouncementChangedPayload({
    $core.List<$core.int>? roomId,
    $core.String? body,
    $fixnum.Int64? revision,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomAnnouncementChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (body != null) result.body = body;
    if (revision != null) result.revision = revision;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomAnnouncementChangedPayload._();

  factory RoomAnnouncementChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomAnnouncementChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomAnnouncementChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomAnnouncementChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomAnnouncementChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomAnnouncementChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'body')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(6, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomAnnouncementChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomAnnouncementChangedPayload copyWith(
          void Function(RoomAnnouncementChangedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomAnnouncementChangedPayload))
          as RoomAnnouncementChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomAnnouncementChangedPayload() / RoomAnnouncementChangedPayload.new instead')
  static RoomAnnouncementChangedPayload create() =>
      RoomAnnouncementChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomAnnouncementChangedPayload._();
  @$core.override
  RoomAnnouncementChangedPayload createEmptyInstance() =>
      RoomAnnouncementChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomAnnouncementChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomAnnouncementChangedPayload>(
          RoomAnnouncementChangedPayload.$_createMessage);
  static RoomAnnouncementChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get body => $_getSZ(1);
  @$pb.TagNumber(2)
  set body($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBody() => $_has(1);
  @$pb.TagNumber(2)
  void clearBody() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get revision => $_getI64(2);
  @$pb.TagNumber(3)
  set revision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get actorUserId => $_getN(3);
  @$pb.TagNumber(4)
  set actorUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasActorUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearActorUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get roomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set roomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomSequence() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServerCreatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearServerCreatedAtMs() => $_clearField(6);
}

class RoomRolePermissionsChangedPayload extends $pb.GeneratedMessage {
  factory RoomRolePermissionsChangedPayload({
    $core.List<$core.int>? roomId,
    RoomMembershipRole? role,
    $core.Iterable<GroupPermissionKind>? permissions,
    $fixnum.Int64? revision,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomRolePermissionsChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (role != null) result.role = role;
    if (permissions != null) result.permissions.addAll(permissions);
    if (revision != null) result.revision = revision;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomRolePermissionsChangedPayload._();

  factory RoomRolePermissionsChangedPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomRolePermissionsChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomRolePermissionsChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomRolePermissionsChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomRolePermissionsChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomRolePermissionsChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<RoomMembershipRole>(2, _omitFieldNames ? '' : 'role',
        enumValues: RoomMembershipRole.values)
    ..pc<GroupPermissionKind>(
        3, _omitFieldNames ? '' : 'permissions', $pb.PbFieldType.KE,
        valueOf: GroupPermissionKind.valueOf,
        enumValues: GroupPermissionKind.values,
        defaultEnumValue: GroupPermissionKind.GROUP_PERMISSION_KIND_UNSPECIFIED)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(7, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomRolePermissionsChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomRolePermissionsChangedPayload copyWith(
          void Function(RoomRolePermissionsChangedPayload) updates) =>
      super.copyWith((message) =>
              updates(message as RoomRolePermissionsChangedPayload))
          as RoomRolePermissionsChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomRolePermissionsChangedPayload() / RoomRolePermissionsChangedPayload.new instead')
  static RoomRolePermissionsChangedPayload create() =>
      RoomRolePermissionsChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomRolePermissionsChangedPayload._();
  @$core.override
  RoomRolePermissionsChangedPayload createEmptyInstance() =>
      RoomRolePermissionsChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomRolePermissionsChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomRolePermissionsChangedPayload>(
          RoomRolePermissionsChangedPayload.$_createMessage);
  static RoomRolePermissionsChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  RoomMembershipRole get role => $_getN(1);
  @$pb.TagNumber(2)
  set role(RoomMembershipRole value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearRole() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<GroupPermissionKind> get permissions => $_getList(2);

  @$pb.TagNumber(4)
  $fixnum.Int64 get revision => $_getI64(3);
  @$pb.TagNumber(4)
  set revision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get actorUserId => $_getN(4);
  @$pb.TagNumber(5)
  set actorUserId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasActorUserId() => $_has(4);
  @$pb.TagNumber(5)
  void clearActorUserId() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get roomSequence => $_getI64(5);
  @$pb.TagNumber(6)
  set roomSequence($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRoomSequence() => $_has(5);
  @$pb.TagNumber(6)
  void clearRoomSequence() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(6);
  @$pb.TagNumber(7)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasServerCreatedAtMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearServerCreatedAtMs() => $_clearField(7);
}

class RoomMemberRoleChangedPayload extends $pb.GeneratedMessage {
  factory RoomMemberRoleChangedPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    RoomMembershipRole? role,
    $fixnum.Int64? membershipRevision,
    $core.List<$core.int>? actorUserId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomMemberRoleChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (role != null) result.role = role;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomMemberRoleChangedPayload._();

  factory RoomMemberRoleChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMemberRoleChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomMemberRoleChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomMemberRoleChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomMemberRoleChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomMemberRoleChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aE<RoomMembershipRole>(3, _omitFieldNames ? '' : 'role',
        enumValues: RoomMembershipRole.values)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(7, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMemberRoleChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomMemberRoleChangedPayload copyWith(
          void Function(RoomMemberRoleChangedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomMemberRoleChangedPayload))
          as RoomMemberRoleChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomMemberRoleChangedPayload() / RoomMemberRoleChangedPayload.new instead')
  static RoomMemberRoleChangedPayload create() =>
      RoomMemberRoleChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomMemberRoleChangedPayload._();
  @$core.override
  RoomMemberRoleChangedPayload createEmptyInstance() =>
      RoomMemberRoleChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomMemberRoleChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomMemberRoleChangedPayload>(
          RoomMemberRoleChangedPayload.$_createMessage);
  static RoomMemberRoleChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  RoomMembershipRole get role => $_getN(2);
  @$pb.TagNumber(3)
  set role(RoomMembershipRole value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRole() => $_has(2);
  @$pb.TagNumber(3)
  void clearRole() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get membershipRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMembershipRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMembershipRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get actorUserId => $_getN(4);
  @$pb.TagNumber(5)
  set actorUserId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasActorUserId() => $_has(4);
  @$pb.TagNumber(5)
  void clearActorUserId() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get roomSequence => $_getI64(5);
  @$pb.TagNumber(6)
  set roomSequence($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRoomSequence() => $_has(5);
  @$pb.TagNumber(6)
  void clearRoomSequence() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(6);
  @$pb.TagNumber(7)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasServerCreatedAtMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearServerCreatedAtMs() => $_clearField(7);
}

class RoomGroupAvatarChangedPayload extends $pb.GeneratedMessage {
  factory RoomGroupAvatarChangedPayload({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? revision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomGroupAvatarChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (revision != null) result.revision = revision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomGroupAvatarChangedPayload._();

  factory RoomGroupAvatarChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomGroupAvatarChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomGroupAvatarChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomGroupAvatarChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomGroupAvatarChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomGroupAvatarChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomGroupAvatarChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomGroupAvatarChangedPayload copyWith(
          void Function(RoomGroupAvatarChangedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomGroupAvatarChangedPayload))
          as RoomGroupAvatarChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomGroupAvatarChangedPayload() / RoomGroupAvatarChangedPayload.new instead')
  static RoomGroupAvatarChangedPayload create() =>
      RoomGroupAvatarChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomGroupAvatarChangedPayload._();
  @$core.override
  RoomGroupAvatarChangedPayload createEmptyInstance() =>
      RoomGroupAvatarChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomGroupAvatarChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomGroupAvatarChangedPayload>(
          RoomGroupAvatarChangedPayload.$_createMessage);
  static RoomGroupAvatarChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get revision => $_getI64(1);
  @$pb.TagNumber(2)
  set revision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get roomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set roomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasServerCreatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearServerCreatedAtMs() => $_clearField(4);
}

class RoomGroupNicknameChangedPayload extends $pb.GeneratedMessage {
  factory RoomGroupNicknameChangedPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    $fixnum.Int64? revision,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = RoomGroupNicknameChangedPayload._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (revision != null) result.revision = revision;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  RoomGroupNicknameChangedPayload._();

  factory RoomGroupNicknameChangedPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomGroupNicknameChangedPayload()..mergeFromBuffer(data, registry);
  factory RoomGroupNicknameChangedPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomGroupNicknameChangedPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomGroupNicknameChangedPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomGroupNicknameChangedPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(5, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomGroupNicknameChangedPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomGroupNicknameChangedPayload copyWith(
          void Function(RoomGroupNicknameChangedPayload) updates) =>
      super.copyWith(
              (message) => updates(message as RoomGroupNicknameChangedPayload))
          as RoomGroupNicknameChangedPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomGroupNicknameChangedPayload() / RoomGroupNicknameChangedPayload.new instead')
  static RoomGroupNicknameChangedPayload create() =>
      RoomGroupNicknameChangedPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomGroupNicknameChangedPayload._();
  @$core.override
  RoomGroupNicknameChangedPayload createEmptyInstance() =>
      RoomGroupNicknameChangedPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomGroupNicknameChangedPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomGroupNicknameChangedPayload>(
          RoomGroupNicknameChangedPayload.$_createMessage);
  static RoomGroupNicknameChangedPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get revision => $_getI64(2);
  @$pb.TagNumber(3)
  set revision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get roomSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set roomSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasServerCreatedAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearServerCreatedAtMs() => $_clearField(5);
}

enum RoomEventPayload_Kind {
  messageAccepted,
  messageEdited,
  messageTombstone,
  memberMuted,
  roomFreezeChanged,
  pinnedMessageChanged,
  announcementChanged,
  rolePermissionsChanged,
  memberRoleChanged,
  groupAvatarChanged,
  groupNicknameChanged,
  groupCreated,
  membershipChanged,
  ownershipTransferred,
  groupDissolved,
  notSet
}

class RoomEventPayload extends $pb.GeneratedMessage {
  factory RoomEventPayload({
    RoomMessageAcceptedPayload? messageAccepted,
    RoomMessageEditedPayload? messageEdited,
    RoomMessageTombstonePayload? messageTombstone,
    RoomMemberMutedPayload? memberMuted,
    RoomFreezeChangedPayload? roomFreezeChanged,
    RoomPinnedMessageChangedPayload? pinnedMessageChanged,
    RoomAnnouncementChangedPayload? announcementChanged,
    RoomRolePermissionsChangedPayload? rolePermissionsChanged,
    RoomMemberRoleChangedPayload? memberRoleChanged,
    RoomGroupAvatarChangedPayload? groupAvatarChanged,
    RoomGroupNicknameChangedPayload? groupNicknameChanged,
    GroupCreatedPayload? groupCreated,
    GroupMembershipChangedPayload? membershipChanged,
    GroupOwnershipTransferredPayload? ownershipTransferred,
    GroupDissolvedPayload? groupDissolved,
  }) {
    final result = RoomEventPayload._();
    if (messageAccepted != null) result.messageAccepted = messageAccepted;
    if (messageEdited != null) result.messageEdited = messageEdited;
    if (messageTombstone != null) result.messageTombstone = messageTombstone;
    if (memberMuted != null) result.memberMuted = memberMuted;
    if (roomFreezeChanged != null) result.roomFreezeChanged = roomFreezeChanged;
    if (pinnedMessageChanged != null)
      result.pinnedMessageChanged = pinnedMessageChanged;
    if (announcementChanged != null)
      result.announcementChanged = announcementChanged;
    if (rolePermissionsChanged != null)
      result.rolePermissionsChanged = rolePermissionsChanged;
    if (memberRoleChanged != null) result.memberRoleChanged = memberRoleChanged;
    if (groupAvatarChanged != null)
      result.groupAvatarChanged = groupAvatarChanged;
    if (groupNicknameChanged != null)
      result.groupNicknameChanged = groupNicknameChanged;
    if (groupCreated != null) result.groupCreated = groupCreated;
    if (membershipChanged != null) result.membershipChanged = membershipChanged;
    if (ownershipTransferred != null)
      result.ownershipTransferred = ownershipTransferred;
    if (groupDissolved != null) result.groupDissolved = groupDissolved;
    return result;
  }

  RoomEventPayload._();

  factory RoomEventPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomEventPayload()..mergeFromBuffer(data, registry);
  factory RoomEventPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomEventPayload()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RoomEventPayload_Kind>
      _RoomEventPayload_KindByTag = {
    1: RoomEventPayload_Kind.messageAccepted,
    2: RoomEventPayload_Kind.messageEdited,
    3: RoomEventPayload_Kind.messageTombstone,
    4: RoomEventPayload_Kind.memberMuted,
    5: RoomEventPayload_Kind.roomFreezeChanged,
    6: RoomEventPayload_Kind.pinnedMessageChanged,
    7: RoomEventPayload_Kind.announcementChanged,
    8: RoomEventPayload_Kind.rolePermissionsChanged,
    9: RoomEventPayload_Kind.memberRoleChanged,
    10: RoomEventPayload_Kind.groupAvatarChanged,
    11: RoomEventPayload_Kind.groupNicknameChanged,
    12: RoomEventPayload_Kind.groupCreated,
    13: RoomEventPayload_Kind.membershipChanged,
    14: RoomEventPayload_Kind.ownershipTransferred,
    15: RoomEventPayload_Kind.groupDissolved,
    0: RoomEventPayload_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomEventPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomEventPayload.$_createMessage)
    ..oo(0, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])
    ..aOM<RoomMessageAcceptedPayload>(
        1, _omitFieldNames ? '' : 'messageAccepted',
        subBuilder: RoomMessageAcceptedPayload.$_createMessage)
    ..aOM<RoomMessageEditedPayload>(2, _omitFieldNames ? '' : 'messageEdited',
        subBuilder: RoomMessageEditedPayload.$_createMessage)
    ..aOM<RoomMessageTombstonePayload>(
        3, _omitFieldNames ? '' : 'messageTombstone',
        subBuilder: RoomMessageTombstonePayload.$_createMessage)
    ..aOM<RoomMemberMutedPayload>(4, _omitFieldNames ? '' : 'memberMuted',
        subBuilder: RoomMemberMutedPayload.$_createMessage)
    ..aOM<RoomFreezeChangedPayload>(
        5, _omitFieldNames ? '' : 'roomFreezeChanged',
        subBuilder: RoomFreezeChangedPayload.$_createMessage)
    ..aOM<RoomPinnedMessageChangedPayload>(
        6, _omitFieldNames ? '' : 'pinnedMessageChanged',
        subBuilder: RoomPinnedMessageChangedPayload.$_createMessage)
    ..aOM<RoomAnnouncementChangedPayload>(
        7, _omitFieldNames ? '' : 'announcementChanged',
        subBuilder: RoomAnnouncementChangedPayload.$_createMessage)
    ..aOM<RoomRolePermissionsChangedPayload>(
        8, _omitFieldNames ? '' : 'rolePermissionsChanged',
        subBuilder: RoomRolePermissionsChangedPayload.$_createMessage)
    ..aOM<RoomMemberRoleChangedPayload>(
        9, _omitFieldNames ? '' : 'memberRoleChanged',
        subBuilder: RoomMemberRoleChangedPayload.$_createMessage)
    ..aOM<RoomGroupAvatarChangedPayload>(
        10, _omitFieldNames ? '' : 'groupAvatarChanged',
        subBuilder: RoomGroupAvatarChangedPayload.$_createMessage)
    ..aOM<RoomGroupNicknameChangedPayload>(
        11, _omitFieldNames ? '' : 'groupNicknameChanged',
        subBuilder: RoomGroupNicknameChangedPayload.$_createMessage)
    ..aOM<GroupCreatedPayload>(12, _omitFieldNames ? '' : 'groupCreated',
        subBuilder: GroupCreatedPayload.$_createMessage)
    ..aOM<GroupMembershipChangedPayload>(
        13, _omitFieldNames ? '' : 'membershipChanged',
        subBuilder: GroupMembershipChangedPayload.$_createMessage)
    ..aOM<GroupOwnershipTransferredPayload>(
        14, _omitFieldNames ? '' : 'ownershipTransferred',
        subBuilder: GroupOwnershipTransferredPayload.$_createMessage)
    ..aOM<GroupDissolvedPayload>(15, _omitFieldNames ? '' : 'groupDissolved',
        subBuilder: GroupDissolvedPayload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomEventPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomEventPayload copyWith(void Function(RoomEventPayload) updates) =>
      super.copyWith((message) => updates(message as RoomEventPayload))
          as RoomEventPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomEventPayload() / RoomEventPayload.new instead')
  static RoomEventPayload create() => RoomEventPayload._();
  static $pb.GeneratedMessage $_createMessage() => RoomEventPayload._();
  @$core.override
  RoomEventPayload createEmptyInstance() => RoomEventPayload._();
  @$core.pragma('dart2js:noInline')
  static RoomEventPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RoomEventPayload>(
          RoomEventPayload.$_createMessage);
  static RoomEventPayload? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  @$pb.TagNumber(8)
  @$pb.TagNumber(9)
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  RoomEventPayload_Kind whichKind() =>
      _RoomEventPayload_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  @$pb.TagNumber(8)
  @$pb.TagNumber(9)
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  RoomMessageAcceptedPayload get messageAccepted => $_getN(0);
  @$pb.TagNumber(1)
  set messageAccepted(RoomMessageAcceptedPayload value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMessageAccepted() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessageAccepted() => $_clearField(1);
  @$pb.TagNumber(1)
  RoomMessageAcceptedPayload ensureMessageAccepted() => $_ensure(0);

  @$pb.TagNumber(2)
  RoomMessageEditedPayload get messageEdited => $_getN(1);
  @$pb.TagNumber(2)
  set messageEdited(RoomMessageEditedPayload value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageEdited() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageEdited() => $_clearField(2);
  @$pb.TagNumber(2)
  RoomMessageEditedPayload ensureMessageEdited() => $_ensure(1);

  @$pb.TagNumber(3)
  RoomMessageTombstonePayload get messageTombstone => $_getN(2);
  @$pb.TagNumber(3)
  set messageTombstone(RoomMessageTombstonePayload value) =>
      $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageTombstone() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageTombstone() => $_clearField(3);
  @$pb.TagNumber(3)
  RoomMessageTombstonePayload ensureMessageTombstone() => $_ensure(2);

  @$pb.TagNumber(4)
  RoomMemberMutedPayload get memberMuted => $_getN(3);
  @$pb.TagNumber(4)
  set memberMuted(RoomMemberMutedPayload value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasMemberMuted() => $_has(3);
  @$pb.TagNumber(4)
  void clearMemberMuted() => $_clearField(4);
  @$pb.TagNumber(4)
  RoomMemberMutedPayload ensureMemberMuted() => $_ensure(3);

  @$pb.TagNumber(5)
  RoomFreezeChangedPayload get roomFreezeChanged => $_getN(4);
  @$pb.TagNumber(5)
  set roomFreezeChanged(RoomFreezeChangedPayload value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomFreezeChanged() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomFreezeChanged() => $_clearField(5);
  @$pb.TagNumber(5)
  RoomFreezeChangedPayload ensureRoomFreezeChanged() => $_ensure(4);

  @$pb.TagNumber(6)
  RoomPinnedMessageChangedPayload get pinnedMessageChanged => $_getN(5);
  @$pb.TagNumber(6)
  set pinnedMessageChanged(RoomPinnedMessageChangedPayload value) =>
      $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasPinnedMessageChanged() => $_has(5);
  @$pb.TagNumber(6)
  void clearPinnedMessageChanged() => $_clearField(6);
  @$pb.TagNumber(6)
  RoomPinnedMessageChangedPayload ensurePinnedMessageChanged() => $_ensure(5);

  @$pb.TagNumber(7)
  RoomAnnouncementChangedPayload get announcementChanged => $_getN(6);
  @$pb.TagNumber(7)
  set announcementChanged(RoomAnnouncementChangedPayload value) =>
      $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasAnnouncementChanged() => $_has(6);
  @$pb.TagNumber(7)
  void clearAnnouncementChanged() => $_clearField(7);
  @$pb.TagNumber(7)
  RoomAnnouncementChangedPayload ensureAnnouncementChanged() => $_ensure(6);

  @$pb.TagNumber(8)
  RoomRolePermissionsChangedPayload get rolePermissionsChanged => $_getN(7);
  @$pb.TagNumber(8)
  set rolePermissionsChanged(RoomRolePermissionsChangedPayload value) =>
      $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasRolePermissionsChanged() => $_has(7);
  @$pb.TagNumber(8)
  void clearRolePermissionsChanged() => $_clearField(8);
  @$pb.TagNumber(8)
  RoomRolePermissionsChangedPayload ensureRolePermissionsChanged() =>
      $_ensure(7);

  @$pb.TagNumber(9)
  RoomMemberRoleChangedPayload get memberRoleChanged => $_getN(8);
  @$pb.TagNumber(9)
  set memberRoleChanged(RoomMemberRoleChangedPayload value) =>
      $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasMemberRoleChanged() => $_has(8);
  @$pb.TagNumber(9)
  void clearMemberRoleChanged() => $_clearField(9);
  @$pb.TagNumber(9)
  RoomMemberRoleChangedPayload ensureMemberRoleChanged() => $_ensure(8);

  @$pb.TagNumber(10)
  RoomGroupAvatarChangedPayload get groupAvatarChanged => $_getN(9);
  @$pb.TagNumber(10)
  set groupAvatarChanged(RoomGroupAvatarChangedPayload value) =>
      $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasGroupAvatarChanged() => $_has(9);
  @$pb.TagNumber(10)
  void clearGroupAvatarChanged() => $_clearField(10);
  @$pb.TagNumber(10)
  RoomGroupAvatarChangedPayload ensureGroupAvatarChanged() => $_ensure(9);

  @$pb.TagNumber(11)
  RoomGroupNicknameChangedPayload get groupNicknameChanged => $_getN(10);
  @$pb.TagNumber(11)
  set groupNicknameChanged(RoomGroupNicknameChangedPayload value) =>
      $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasGroupNicknameChanged() => $_has(10);
  @$pb.TagNumber(11)
  void clearGroupNicknameChanged() => $_clearField(11);
  @$pb.TagNumber(11)
  RoomGroupNicknameChangedPayload ensureGroupNicknameChanged() => $_ensure(10);

  @$pb.TagNumber(12)
  GroupCreatedPayload get groupCreated => $_getN(11);
  @$pb.TagNumber(12)
  set groupCreated(GroupCreatedPayload value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasGroupCreated() => $_has(11);
  @$pb.TagNumber(12)
  void clearGroupCreated() => $_clearField(12);
  @$pb.TagNumber(12)
  GroupCreatedPayload ensureGroupCreated() => $_ensure(11);

  @$pb.TagNumber(13)
  GroupMembershipChangedPayload get membershipChanged => $_getN(12);
  @$pb.TagNumber(13)
  set membershipChanged(GroupMembershipChangedPayload value) =>
      $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasMembershipChanged() => $_has(12);
  @$pb.TagNumber(13)
  void clearMembershipChanged() => $_clearField(13);
  @$pb.TagNumber(13)
  GroupMembershipChangedPayload ensureMembershipChanged() => $_ensure(12);

  @$pb.TagNumber(14)
  GroupOwnershipTransferredPayload get ownershipTransferred => $_getN(13);
  @$pb.TagNumber(14)
  set ownershipTransferred(GroupOwnershipTransferredPayload value) =>
      $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasOwnershipTransferred() => $_has(13);
  @$pb.TagNumber(14)
  void clearOwnershipTransferred() => $_clearField(14);
  @$pb.TagNumber(14)
  GroupOwnershipTransferredPayload ensureOwnershipTransferred() => $_ensure(13);

  @$pb.TagNumber(15)
  GroupDissolvedPayload get groupDissolved => $_getN(14);
  @$pb.TagNumber(15)
  set groupDissolved(GroupDissolvedPayload value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasGroupDissolved() => $_has(14);
  @$pb.TagNumber(15)
  void clearGroupDissolved() => $_clearField(15);
  @$pb.TagNumber(15)
  GroupDissolvedPayload ensureGroupDissolved() => $_ensure(14);
}

class GroupEventPull extends $pb.GeneratedMessage {
  factory GroupEventPull({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? afterRoomSequence,
    $core.int? pageSize,
  }) {
    final result = GroupEventPull._();
    if (roomId != null) result.roomId = roomId;
    if (afterRoomSequence != null) result.afterRoomSequence = afterRoomSequence;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  GroupEventPull._();

  factory GroupEventPull.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPull()..mergeFromBuffer(data, registry);
  factory GroupEventPull.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPull()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventPull',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventPull.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'afterRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPull clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPull copyWith(void Function(GroupEventPull) updates) =>
      super.copyWith((message) => updates(message as GroupEventPull))
          as GroupEventPull;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupEventPull() / GroupEventPull.new instead')
  static GroupEventPull create() => GroupEventPull._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventPull._();
  @$core.override
  GroupEventPull createEmptyInstance() => GroupEventPull._();
  @$core.pragma('dart2js:noInline')
  static GroupEventPull getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupEventPull>(
          GroupEventPull.$_createMessage);
  static GroupEventPull? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get afterRoomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set afterRoomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAfterRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearAfterRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);
}

class GroupEventPullBatch extends $pb.GeneratedMessage {
  factory GroupEventPullBatch({
    $core.Iterable<GroupEventPull>? rooms,
  }) {
    final result = GroupEventPullBatch._();
    if (rooms != null) result.rooms.addAll(rooms);
    return result;
  }

  GroupEventPullBatch._();

  factory GroupEventPullBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPullBatch()..mergeFromBuffer(data, registry);
  factory GroupEventPullBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPullBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventPullBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventPullBatch.$_createMessage)
    ..pPM<GroupEventPull>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: GroupEventPull.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPullBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPullBatch copyWith(void Function(GroupEventPullBatch) updates) =>
      super.copyWith((message) => updates(message as GroupEventPullBatch))
          as GroupEventPullBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GroupEventPullBatch() / GroupEventPullBatch.new instead')
  static GroupEventPullBatch create() => GroupEventPullBatch._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventPullBatch._();
  @$core.override
  GroupEventPullBatch createEmptyInstance() => GroupEventPullBatch._();
  @$core.pragma('dart2js:noInline')
  static GroupEventPullBatch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventPullBatch>(
          GroupEventPullBatch.$_createMessage);
  static GroupEventPullBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<GroupEventPull> get rooms => $_getList(0);
}

enum GroupEventPageResult_Result { page, error, notSet }

class GroupEventPageResult extends $pb.GeneratedMessage {
  factory GroupEventPageResult({
    $core.List<$core.int>? roomId,
    GroupEventPage? page,
    Error? error,
  }) {
    final result = GroupEventPageResult._();
    if (roomId != null) result.roomId = roomId;
    if (page != null) result.page = page;
    if (error != null) result.error = error;
    return result;
  }

  GroupEventPageResult._();

  factory GroupEventPageResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPageResult()..mergeFromBuffer(data, registry);
  factory GroupEventPageResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPageResult()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, GroupEventPageResult_Result>
      _GroupEventPageResult_ResultByTag = {
    2: GroupEventPageResult_Result.page,
    3: GroupEventPageResult_Result.error,
    0: GroupEventPageResult_Result.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventPageResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventPageResult.$_createMessage)
    ..oo(0, [2, 3])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOM<GroupEventPage>(2, _omitFieldNames ? '' : 'page',
        subBuilder: GroupEventPage.$_createMessage)
    ..aOM<Error>(3, _omitFieldNames ? '' : 'error',
        subBuilder: Error.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPageResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPageResult copyWith(void Function(GroupEventPageResult) updates) =>
      super.copyWith((message) => updates(message as GroupEventPageResult))
          as GroupEventPageResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupEventPageResult() / GroupEventPageResult.new instead')
  static GroupEventPageResult create() => GroupEventPageResult._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventPageResult._();
  @$core.override
  GroupEventPageResult createEmptyInstance() => GroupEventPageResult._();
  @$core.pragma('dart2js:noInline')
  static GroupEventPageResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventPageResult>(
          GroupEventPageResult.$_createMessage);
  static GroupEventPageResult? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  GroupEventPageResult_Result whichResult() =>
      _GroupEventPageResult_ResultByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearResult() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  GroupEventPage get page => $_getN(1);
  @$pb.TagNumber(2)
  set page(GroupEventPage value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPage() => $_has(1);
  @$pb.TagNumber(2)
  void clearPage() => $_clearField(2);
  @$pb.TagNumber(2)
  GroupEventPage ensurePage() => $_ensure(1);

  @$pb.TagNumber(3)
  Error get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(Error value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  Error ensureError() => $_ensure(2);
}

class GroupEventPageBatch extends $pb.GeneratedMessage {
  factory GroupEventPageBatch({
    $core.Iterable<GroupEventPageResult>? rooms,
  }) {
    final result = GroupEventPageBatch._();
    if (rooms != null) result.rooms.addAll(rooms);
    return result;
  }

  GroupEventPageBatch._();

  factory GroupEventPageBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPageBatch()..mergeFromBuffer(data, registry);
  factory GroupEventPageBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPageBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventPageBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventPageBatch.$_createMessage)
    ..pPM<GroupEventPageResult>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: GroupEventPageResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPageBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPageBatch copyWith(void Function(GroupEventPageBatch) updates) =>
      super.copyWith((message) => updates(message as GroupEventPageBatch))
          as GroupEventPageBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GroupEventPageBatch() / GroupEventPageBatch.new instead')
  static GroupEventPageBatch create() => GroupEventPageBatch._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventPageBatch._();
  @$core.override
  GroupEventPageBatch createEmptyInstance() => GroupEventPageBatch._();
  @$core.pragma('dart2js:noInline')
  static GroupEventPageBatch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventPageBatch>(
          GroupEventPageBatch.$_createMessage);
  static GroupEventPageBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<GroupEventPageResult> get rooms => $_getList(0);
}

class GroupEvent extends $pb.GeneratedMessage {
  factory GroupEvent({
    $core.List<$core.int>? sourceEventId,
    $fixnum.Int64? roomSequence,
    RoomEventPayload? payload,
  }) {
    final result = GroupEvent._();
    if (sourceEventId != null) result.sourceEventId = sourceEventId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (payload != null) result.payload = payload;
    return result;
  }

  GroupEvent._();

  factory GroupEvent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEvent()..mergeFromBuffer(data, registry);
  factory GroupEvent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEvent()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEvent.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'sourceEventId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<RoomEventPayload>(3, _omitFieldNames ? '' : 'payload',
        subBuilder: RoomEventPayload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEvent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEvent copyWith(void Function(GroupEvent) updates) =>
      super.copyWith((message) => updates(message as GroupEvent)) as GroupEvent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupEvent() / GroupEvent.new instead')
  static GroupEvent create() => GroupEvent._();
  static $pb.GeneratedMessage $_createMessage() => GroupEvent._();
  @$core.override
  GroupEvent createEmptyInstance() => GroupEvent._();
  @$core.pragma('dart2js:noInline')
  static GroupEvent getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEvent>(GroupEvent.$_createMessage);
  static GroupEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get sourceEventId => $_getN(0);
  @$pb.TagNumber(1)
  set sourceEventId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSourceEventId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceEventId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get roomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set roomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  RoomEventPayload get payload => $_getN(2);
  @$pb.TagNumber(3)
  set payload(RoomEventPayload value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasPayload() => $_has(2);
  @$pb.TagNumber(3)
  void clearPayload() => $_clearField(3);
  @$pb.TagNumber(3)
  RoomEventPayload ensurePayload() => $_ensure(2);
}

class GroupEventPage extends $pb.GeneratedMessage {
  factory GroupEventPage({
    $core.List<$core.int>? roomId,
    $core.Iterable<GroupEvent>? events,
    $fixnum.Int64? nextRoomSequence,
    $core.bool? hasMore,
    $fixnum.Int64? logTrimmedThroughRoomSequence,
  }) {
    final result = GroupEventPage._();
    if (roomId != null) result.roomId = roomId;
    if (events != null) result.events.addAll(events);
    if (nextRoomSequence != null) result.nextRoomSequence = nextRoomSequence;
    if (hasMore != null) result.hasMore = hasMore;
    if (logTrimmedThroughRoomSequence != null)
      result.logTrimmedThroughRoomSequence = logTrimmedThroughRoomSequence;
    return result;
  }

  GroupEventPage._();

  factory GroupEventPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPage()..mergeFromBuffer(data, registry);
  factory GroupEventPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventPage.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..pPM<GroupEvent>(2, _omitFieldNames ? '' : 'events',
        subBuilder: GroupEvent.$_createMessage)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'nextRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(4, _omitFieldNames ? '' : 'hasMore')
    ..a<$fixnum.Int64>(
        5,
        _omitFieldNames ? '' : 'logTrimmedThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventPage copyWith(void Function(GroupEventPage) updates) =>
      super.copyWith((message) => updates(message as GroupEventPage))
          as GroupEventPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupEventPage() / GroupEventPage.new instead')
  static GroupEventPage create() => GroupEventPage._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventPage._();
  @$core.override
  GroupEventPage createEmptyInstance() => GroupEventPage._();
  @$core.pragma('dart2js:noInline')
  static GroupEventPage getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupEventPage>(
          GroupEventPage.$_createMessage);
  static GroupEventPage? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<GroupEvent> get events => $_getList(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get nextRoomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set nextRoomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNextRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearNextRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get hasMore => $_getBF(3);
  @$pb.TagNumber(4)
  set hasMore($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasHasMore() => $_has(3);
  @$pb.TagNumber(4)
  void clearHasMore() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get logTrimmedThroughRoomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set logTrimmedThroughRoomSequence($fixnum.Int64 value) =>
      $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLogTrimmedThroughRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearLogTrimmedThroughRoomSequence() => $_clearField(5);
}

class GroupEventTailPull extends $pb.GeneratedMessage {
  factory GroupEventTailPull({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? beforeRoomSequence,
    $core.int? pageSize,
  }) {
    final result = GroupEventTailPull._();
    if (roomId != null) result.roomId = roomId;
    if (beforeRoomSequence != null)
      result.beforeRoomSequence = beforeRoomSequence;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  GroupEventTailPull._();

  factory GroupEventTailPull.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventTailPull()..mergeFromBuffer(data, registry);
  factory GroupEventTailPull.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventTailPull()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventTailPull',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventTailPull.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'beforeRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventTailPull clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventTailPull copyWith(void Function(GroupEventTailPull) updates) =>
      super.copyWith((message) => updates(message as GroupEventTailPull))
          as GroupEventTailPull;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupEventTailPull() / GroupEventTailPull.new instead')
  static GroupEventTailPull create() => GroupEventTailPull._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventTailPull._();
  @$core.override
  GroupEventTailPull createEmptyInstance() => GroupEventTailPull._();
  @$core.pragma('dart2js:noInline')
  static GroupEventTailPull getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventTailPull>(
          GroupEventTailPull.$_createMessage);
  static GroupEventTailPull? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get beforeRoomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set beforeRoomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBeforeRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearBeforeRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);
}

class GroupEventTailPage extends $pb.GeneratedMessage {
  factory GroupEventTailPage({
    $core.List<$core.int>? roomId,
    $core.Iterable<GroupEvent>? events,
    $fixnum.Int64? oldestReturnedSequence,
    $fixnum.Int64? newestReturnedSequence,
    $fixnum.Int64? headRoomSequence,
    $core.bool? hasOlder,
    $fixnum.Int64? logTrimmedThroughRoomSequence,
  }) {
    final result = GroupEventTailPage._();
    if (roomId != null) result.roomId = roomId;
    if (events != null) result.events.addAll(events);
    if (oldestReturnedSequence != null)
      result.oldestReturnedSequence = oldestReturnedSequence;
    if (newestReturnedSequence != null)
      result.newestReturnedSequence = newestReturnedSequence;
    if (headRoomSequence != null) result.headRoomSequence = headRoomSequence;
    if (hasOlder != null) result.hasOlder = hasOlder;
    if (logTrimmedThroughRoomSequence != null)
      result.logTrimmedThroughRoomSequence = logTrimmedThroughRoomSequence;
    return result;
  }

  GroupEventTailPage._();

  factory GroupEventTailPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventTailPage()..mergeFromBuffer(data, registry);
  factory GroupEventTailPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventTailPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventTailPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventTailPage.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..pPM<GroupEvent>(2, _omitFieldNames ? '' : 'events',
        subBuilder: GroupEvent.$_createMessage)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'oldestReturnedSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'newestReturnedSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'headRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(6, _omitFieldNames ? '' : 'hasOlder')
    ..a<$fixnum.Int64>(
        7,
        _omitFieldNames ? '' : 'logTrimmedThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventTailPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventTailPage copyWith(void Function(GroupEventTailPage) updates) =>
      super.copyWith((message) => updates(message as GroupEventTailPage))
          as GroupEventTailPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupEventTailPage() / GroupEventTailPage.new instead')
  static GroupEventTailPage create() => GroupEventTailPage._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventTailPage._();
  @$core.override
  GroupEventTailPage createEmptyInstance() => GroupEventTailPage._();
  @$core.pragma('dart2js:noInline')
  static GroupEventTailPage getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventTailPage>(
          GroupEventTailPage.$_createMessage);
  static GroupEventTailPage? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<GroupEvent> get events => $_getList(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get oldestReturnedSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set oldestReturnedSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasOldestReturnedSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearOldestReturnedSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get newestReturnedSequence => $_getI64(3);
  @$pb.TagNumber(4)
  set newestReturnedSequence($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNewestReturnedSequence() => $_has(3);
  @$pb.TagNumber(4)
  void clearNewestReturnedSequence() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get headRoomSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set headRoomSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHeadRoomSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearHeadRoomSequence() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get hasOlder => $_getBF(5);
  @$pb.TagNumber(6)
  set hasOlder($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasHasOlder() => $_has(5);
  @$pb.TagNumber(6)
  void clearHasOlder() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get logTrimmedThroughRoomSequence => $_getI64(6);
  @$pb.TagNumber(7)
  set logTrimmedThroughRoomSequence($fixnum.Int64 value) =>
      $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasLogTrimmedThroughRoomSequence() => $_has(6);
  @$pb.TagNumber(7)
  void clearLogTrimmedThroughRoomSequence() => $_clearField(7);
}

class GroupEventSubscribe extends $pb.GeneratedMessage {
  factory GroupEventSubscribe({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? afterRoomSequence,
  }) {
    final result = GroupEventSubscribe._();
    if (roomId != null) result.roomId = roomId;
    if (afterRoomSequence != null) result.afterRoomSequence = afterRoomSequence;
    return result;
  }

  GroupEventSubscribe._();

  factory GroupEventSubscribe.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventSubscribe()..mergeFromBuffer(data, registry);
  factory GroupEventSubscribe.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventSubscribe()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventSubscribe',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventSubscribe.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'afterRoomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventSubscribe clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventSubscribe copyWith(void Function(GroupEventSubscribe) updates) =>
      super.copyWith((message) => updates(message as GroupEventSubscribe))
          as GroupEventSubscribe;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GroupEventSubscribe() / GroupEventSubscribe.new instead')
  static GroupEventSubscribe create() => GroupEventSubscribe._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventSubscribe._();
  @$core.override
  GroupEventSubscribe createEmptyInstance() => GroupEventSubscribe._();
  @$core.pragma('dart2js:noInline')
  static GroupEventSubscribe getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventSubscribe>(
          GroupEventSubscribe.$_createMessage);
  static GroupEventSubscribe? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get afterRoomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set afterRoomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAfterRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearAfterRoomSequence() => $_clearField(2);
}

class GroupEventSubscribed extends $pb.GeneratedMessage {
  factory GroupEventSubscribed({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? highWatermark,
    $fixnum.Int64? membershipRevision,
  }) {
    final result = GroupEventSubscribed._();
    if (roomId != null) result.roomId = roomId;
    if (highWatermark != null) result.highWatermark = highWatermark;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    return result;
  }

  GroupEventSubscribed._();

  factory GroupEventSubscribed.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventSubscribed()..mergeFromBuffer(data, registry);
  factory GroupEventSubscribed.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventSubscribed()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventSubscribed',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventSubscribed.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'highWatermark', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventSubscribed clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventSubscribed copyWith(void Function(GroupEventSubscribed) updates) =>
      super.copyWith((message) => updates(message as GroupEventSubscribed))
          as GroupEventSubscribed;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupEventSubscribed() / GroupEventSubscribed.new instead')
  static GroupEventSubscribed create() => GroupEventSubscribed._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventSubscribed._();
  @$core.override
  GroupEventSubscribed createEmptyInstance() => GroupEventSubscribed._();
  @$core.pragma('dart2js:noInline')
  static GroupEventSubscribed getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventSubscribed>(
          GroupEventSubscribed.$_createMessage);
  static GroupEventSubscribed? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get highWatermark => $_getI64(1);
  @$pb.TagNumber(2)
  set highWatermark($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHighWatermark() => $_has(1);
  @$pb.TagNumber(2)
  void clearHighWatermark() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get membershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearMembershipRevision() => $_clearField(3);
}

class GroupEventUnsubscribe extends $pb.GeneratedMessage {
  factory GroupEventUnsubscribe({
    $core.List<$core.int>? roomId,
  }) {
    final result = GroupEventUnsubscribe._();
    if (roomId != null) result.roomId = roomId;
    return result;
  }

  GroupEventUnsubscribe._();

  factory GroupEventUnsubscribe.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventUnsubscribe()..mergeFromBuffer(data, registry);
  factory GroupEventUnsubscribe.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventUnsubscribe()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventUnsubscribe',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventUnsubscribe.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventUnsubscribe clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventUnsubscribe copyWith(
          void Function(GroupEventUnsubscribe) updates) =>
      super.copyWith((message) => updates(message as GroupEventUnsubscribe))
          as GroupEventUnsubscribe;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupEventUnsubscribe() / GroupEventUnsubscribe.new instead')
  static GroupEventUnsubscribe create() => GroupEventUnsubscribe._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventUnsubscribe._();
  @$core.override
  GroupEventUnsubscribe createEmptyInstance() => GroupEventUnsubscribe._();
  @$core.pragma('dart2js:noInline')
  static GroupEventUnsubscribe getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventUnsubscribe>(
          GroupEventUnsubscribe.$_createMessage);
  static GroupEventUnsubscribe? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);
}

class GroupEventAvailable extends $pb.GeneratedMessage {
  factory GroupEventAvailable({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? highWatermark,
    GroupEvent? singleEvent,
    $core.Iterable<GroupEvent>? liveEvents,
  }) {
    final result = GroupEventAvailable._();
    if (roomId != null) result.roomId = roomId;
    if (highWatermark != null) result.highWatermark = highWatermark;
    if (singleEvent != null) result.singleEvent = singleEvent;
    if (liveEvents != null) result.liveEvents.addAll(liveEvents);
    return result;
  }

  GroupEventAvailable._();

  factory GroupEventAvailable.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventAvailable()..mergeFromBuffer(data, registry);
  factory GroupEventAvailable.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupEventAvailable()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupEventAvailable',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupEventAvailable.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'highWatermark', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<GroupEvent>(3, _omitFieldNames ? '' : 'singleEvent',
        subBuilder: GroupEvent.$_createMessage)
    ..pPM<GroupEvent>(4, _omitFieldNames ? '' : 'liveEvents',
        subBuilder: GroupEvent.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventAvailable clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupEventAvailable copyWith(void Function(GroupEventAvailable) updates) =>
      super.copyWith((message) => updates(message as GroupEventAvailable))
          as GroupEventAvailable;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GroupEventAvailable() / GroupEventAvailable.new instead')
  static GroupEventAvailable create() => GroupEventAvailable._();
  static $pb.GeneratedMessage $_createMessage() => GroupEventAvailable._();
  @$core.override
  GroupEventAvailable createEmptyInstance() => GroupEventAvailable._();
  @$core.pragma('dart2js:noInline')
  static GroupEventAvailable getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupEventAvailable>(
          GroupEventAvailable.$_createMessage);
  static GroupEventAvailable? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get highWatermark => $_getI64(1);
  @$pb.TagNumber(2)
  set highWatermark($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHighWatermark() => $_has(1);
  @$pb.TagNumber(2)
  void clearHighWatermark() => $_clearField(2);

  @$pb.TagNumber(3)
  GroupEvent get singleEvent => $_getN(2);
  @$pb.TagNumber(3)
  set singleEvent(GroupEvent value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSingleEvent() => $_has(2);
  @$pb.TagNumber(3)
  void clearSingleEvent() => $_clearField(3);
  @$pb.TagNumber(3)
  GroupEvent ensureSingleEvent() => $_ensure(2);

  @$pb.TagNumber(4)
  $pb.PbList<GroupEvent> get liveEvents => $_getList(3);
}

enum ProfilePresentationKey_Context {
  relationship,
  directConversation,
  roomId,
  groupJoinReviewRoomId,
  notSet
}

class ProfilePresentationKey extends $pb.GeneratedMessage {
  factory ProfilePresentationKey({
    $core.List<$core.int>? userId,
    $core.bool? relationship,
    $core.bool? directConversation,
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? groupJoinReviewRoomId,
  }) {
    final result = ProfilePresentationKey._();
    if (userId != null) result.userId = userId;
    if (relationship != null) result.relationship = relationship;
    if (directConversation != null)
      result.directConversation = directConversation;
    if (roomId != null) result.roomId = roomId;
    if (groupJoinReviewRoomId != null)
      result.groupJoinReviewRoomId = groupJoinReviewRoomId;
    return result;
  }

  ProfilePresentationKey._();

  factory ProfilePresentationKey.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProfilePresentationKey()..mergeFromBuffer(data, registry);
  factory ProfilePresentationKey.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProfilePresentationKey()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ProfilePresentationKey_Context>
      _ProfilePresentationKey_ContextByTag = {
    2: ProfilePresentationKey_Context.relationship,
    3: ProfilePresentationKey_Context.directConversation,
    4: ProfilePresentationKey_Context.roomId,
    5: ProfilePresentationKey_Context.groupJoinReviewRoomId,
    0: ProfilePresentationKey_Context.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProfilePresentationKey',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ProfilePresentationKey.$_createMessage)
    ..oo(0, [2, 3, 4, 5])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'relationship')
    ..aOB(3, _omitFieldNames ? '' : 'directConversation')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'groupJoinReviewRoomId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProfilePresentationKey clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProfilePresentationKey copyWith(
          void Function(ProfilePresentationKey) updates) =>
      super.copyWith((message) => updates(message as ProfilePresentationKey))
          as ProfilePresentationKey;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ProfilePresentationKey() / ProfilePresentationKey.new instead')
  static ProfilePresentationKey create() => ProfilePresentationKey._();
  static $pb.GeneratedMessage $_createMessage() => ProfilePresentationKey._();
  @$core.override
  ProfilePresentationKey createEmptyInstance() => ProfilePresentationKey._();
  @$core.pragma('dart2js:noInline')
  static ProfilePresentationKey getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ProfilePresentationKey>(
          ProfilePresentationKey.$_createMessage);
  static ProfilePresentationKey? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  ProfilePresentationKey_Context whichContext() =>
      _ProfilePresentationKey_ContextByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  void clearContext() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get relationship => $_getBF(1);
  @$pb.TagNumber(2)
  set relationship($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRelationship() => $_has(1);
  @$pb.TagNumber(2)
  void clearRelationship() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get directConversation => $_getBF(2);
  @$pb.TagNumber(3)
  set directConversation($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDirectConversation() => $_has(2);
  @$pb.TagNumber(3)
  void clearDirectConversation() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get roomId => $_getN(3);
  @$pb.TagNumber(4)
  set roomId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRoomId() => $_has(3);
  @$pb.TagNumber(4)
  void clearRoomId() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get groupJoinReviewRoomId => $_getN(4);
  @$pb.TagNumber(5)
  set groupJoinReviewRoomId($core.List<$core.int> value) =>
      $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasGroupJoinReviewRoomId() => $_has(4);
  @$pb.TagNumber(5)
  void clearGroupJoinReviewRoomId() => $_clearField(5);
}

class PresentationAuthorityVersionWire extends $pb.GeneratedMessage {
  factory PresentationAuthorityVersionWire({
    $fixnum.Int64? controlSequence,
    $core.List<$core.int>? roomId,
    $fixnum.Int64? membershipRevision,
    $fixnum.Int64? permissionRevision,
  }) {
    final result = PresentationAuthorityVersionWire._();
    if (controlSequence != null) result.controlSequence = controlSequence;
    if (roomId != null) result.roomId = roomId;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (permissionRevision != null)
      result.permissionRevision = permissionRevision;
    return result;
  }

  PresentationAuthorityVersionWire._();

  factory PresentationAuthorityVersionWire.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentationAuthorityVersionWire()..mergeFromBuffer(data, registry);
  factory PresentationAuthorityVersionWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentationAuthorityVersionWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresentationAuthorityVersionWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresentationAuthorityVersionWire.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'controlSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'permissionRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentationAuthorityVersionWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentationAuthorityVersionWire copyWith(
          void Function(PresentationAuthorityVersionWire) updates) =>
      super.copyWith(
              (message) => updates(message as PresentationAuthorityVersionWire))
          as PresentationAuthorityVersionWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PresentationAuthorityVersionWire() / PresentationAuthorityVersionWire.new instead')
  static PresentationAuthorityVersionWire create() =>
      PresentationAuthorityVersionWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      PresentationAuthorityVersionWire._();
  @$core.override
  PresentationAuthorityVersionWire createEmptyInstance() =>
      PresentationAuthorityVersionWire._();
  @$core.pragma('dart2js:noInline')
  static PresentationAuthorityVersionWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresentationAuthorityVersionWire>(
          PresentationAuthorityVersionWire.$_createMessage);
  static PresentationAuthorityVersionWire? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get controlSequence => $_getI64(0);
  @$pb.TagNumber(1)
  set controlSequence($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasControlSequence() => $_has(0);
  @$pb.TagNumber(1)
  void clearControlSequence() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get membershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get permissionRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set permissionRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPermissionRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearPermissionRevision() => $_clearField(4);
}

class PublicIdentityWire extends $pb.GeneratedMessage {
  factory PublicIdentityWire({
    $core.List<$core.int>? userId,
    $core.String? handle,
    $core.String? displayName,
    AccountDisplayKind? accountKind,
  }) {
    final result = PublicIdentityWire._();
    if (userId != null) result.userId = userId;
    if (handle != null) result.handle = handle;
    if (displayName != null) result.displayName = displayName;
    if (accountKind != null) result.accountKind = accountKind;
    return result;
  }

  PublicIdentityWire._();

  factory PublicIdentityWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PublicIdentityWire()..mergeFromBuffer(data, registry);
  factory PublicIdentityWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PublicIdentityWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PublicIdentityWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PublicIdentityWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'handle')
    ..aOS(3, _omitFieldNames ? '' : 'displayName')
    ..aE<AccountDisplayKind>(4, _omitFieldNames ? '' : 'accountKind',
        enumValues: AccountDisplayKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PublicIdentityWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PublicIdentityWire copyWith(void Function(PublicIdentityWire) updates) =>
      super.copyWith((message) => updates(message as PublicIdentityWire))
          as PublicIdentityWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PublicIdentityWire() / PublicIdentityWire.new instead')
  static PublicIdentityWire create() => PublicIdentityWire._();
  static $pb.GeneratedMessage $_createMessage() => PublicIdentityWire._();
  @$core.override
  PublicIdentityWire createEmptyInstance() => PublicIdentityWire._();
  @$core.pragma('dart2js:noInline')
  static PublicIdentityWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PublicIdentityWire>(
          PublicIdentityWire.$_createMessage);
  static PublicIdentityWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get handle => $_getSZ(1);
  @$pb.TagNumber(2)
  set handle($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHandle() => $_has(1);
  @$pb.TagNumber(2)
  void clearHandle() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get displayName => $_getSZ(2);
  @$pb.TagNumber(3)
  set displayName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDisplayName() => $_has(2);
  @$pb.TagNumber(3)
  void clearDisplayName() => $_clearField(3);

  @$pb.TagNumber(4)
  AccountDisplayKind get accountKind => $_getN(3);
  @$pb.TagNumber(4)
  set accountKind(AccountDisplayKind value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasAccountKind() => $_has(3);
  @$pb.TagNumber(4)
  void clearAccountKind() => $_clearField(4);
}

class ProfileViewWire extends $pb.GeneratedMessage {
  factory ProfileViewWire({
    $core.List<$core.int>? userId,
    PublicIdentityWire? publicIdentity,
    $core.List<$core.int>? avatarMediaId,
    ProfileVisibilityState? state,
    $fixnum.Int64? revision,
    $fixnum.Int64? visibilityRevision,
  }) {
    final result = ProfileViewWire._();
    if (userId != null) result.userId = userId;
    if (publicIdentity != null) result.publicIdentity = publicIdentity;
    if (avatarMediaId != null) result.avatarMediaId = avatarMediaId;
    if (state != null) result.state = state;
    if (revision != null) result.revision = revision;
    if (visibilityRevision != null)
      result.visibilityRevision = visibilityRevision;
    return result;
  }

  ProfileViewWire._();

  factory ProfileViewWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProfileViewWire()..mergeFromBuffer(data, registry);
  factory ProfileViewWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProfileViewWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProfileViewWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ProfileViewWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aOM<PublicIdentityWire>(2, _omitFieldNames ? '' : 'publicIdentity',
        subBuilder: PublicIdentityWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'avatarMediaId', $pb.PbFieldType.OY)
    ..aE<ProfileVisibilityState>(4, _omitFieldNames ? '' : 'state',
        enumValues: ProfileVisibilityState.values)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'visibilityRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProfileViewWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProfileViewWire copyWith(void Function(ProfileViewWire) updates) =>
      super.copyWith((message) => updates(message as ProfileViewWire))
          as ProfileViewWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ProfileViewWire() / ProfileViewWire.new instead')
  static ProfileViewWire create() => ProfileViewWire._();
  static $pb.GeneratedMessage $_createMessage() => ProfileViewWire._();
  @$core.override
  ProfileViewWire createEmptyInstance() => ProfileViewWire._();
  @$core.pragma('dart2js:noInline')
  static ProfileViewWire getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ProfileViewWire>(
          ProfileViewWire.$_createMessage);
  static ProfileViewWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  PublicIdentityWire get publicIdentity => $_getN(1);
  @$pb.TagNumber(2)
  set publicIdentity(PublicIdentityWire value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPublicIdentity() => $_has(1);
  @$pb.TagNumber(2)
  void clearPublicIdentity() => $_clearField(2);
  @$pb.TagNumber(2)
  PublicIdentityWire ensurePublicIdentity() => $_ensure(1);

  @$pb.TagNumber(3)
  $core.List<$core.int> get avatarMediaId => $_getN(2);
  @$pb.TagNumber(3)
  set avatarMediaId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAvatarMediaId() => $_has(2);
  @$pb.TagNumber(3)
  void clearAvatarMediaId() => $_clearField(3);

  @$pb.TagNumber(4)
  ProfileVisibilityState get state => $_getN(3);
  @$pb.TagNumber(4)
  set state(ProfileVisibilityState value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasState() => $_has(3);
  @$pb.TagNumber(4)
  void clearState() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get revision => $_getI64(4);
  @$pb.TagNumber(5)
  set revision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get visibilityRevision => $_getI64(5);
  @$pb.TagNumber(6)
  set visibilityRevision($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasVisibilityRevision() => $_has(5);
  @$pb.TagNumber(6)
  void clearVisibilityRevision() => $_clearField(6);
}

class PresentationAccessLeaseWire extends $pb.GeneratedMessage {
  factory PresentationAccessLeaseWire({
    $core.List<$core.int>? actorUserId,
    $core.List<$core.int>? deviceId,
    ProfilePresentationKey? key,
    $fixnum.Int64? profileRevision,
    $fixnum.Int64? visibilityRevision,
    $fixnum.Int64? contextRevision,
    PresentationAuthorityVersionWire? authorityVersion,
    $fixnum.Int64? observedAtMs,
    $fixnum.Int64? validUntilMs,
  }) {
    final result = PresentationAccessLeaseWire._();
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (deviceId != null) result.deviceId = deviceId;
    if (key != null) result.key = key;
    if (profileRevision != null) result.profileRevision = profileRevision;
    if (visibilityRevision != null)
      result.visibilityRevision = visibilityRevision;
    if (contextRevision != null) result.contextRevision = contextRevision;
    if (authorityVersion != null) result.authorityVersion = authorityVersion;
    if (observedAtMs != null) result.observedAtMs = observedAtMs;
    if (validUntilMs != null) result.validUntilMs = validUntilMs;
    return result;
  }

  PresentationAccessLeaseWire._();

  factory PresentationAccessLeaseWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentationAccessLeaseWire()..mergeFromBuffer(data, registry);
  factory PresentationAccessLeaseWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentationAccessLeaseWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresentationAccessLeaseWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresentationAccessLeaseWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'deviceId', $pb.PbFieldType.OY)
    ..aOM<ProfilePresentationKey>(3, _omitFieldNames ? '' : 'key',
        subBuilder: ProfilePresentationKey.$_createMessage)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'profileRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'visibilityRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'contextRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<PresentationAuthorityVersionWire>(
        7, _omitFieldNames ? '' : 'authorityVersion',
        subBuilder: PresentationAuthorityVersionWire.$_createMessage)
    ..aInt64(8, _omitFieldNames ? '' : 'observedAtMs')
    ..aInt64(9, _omitFieldNames ? '' : 'validUntilMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentationAccessLeaseWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentationAccessLeaseWire copyWith(
          void Function(PresentationAccessLeaseWire) updates) =>
      super.copyWith(
              (message) => updates(message as PresentationAccessLeaseWire))
          as PresentationAccessLeaseWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PresentationAccessLeaseWire() / PresentationAccessLeaseWire.new instead')
  static PresentationAccessLeaseWire create() =>
      PresentationAccessLeaseWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      PresentationAccessLeaseWire._();
  @$core.override
  PresentationAccessLeaseWire createEmptyInstance() =>
      PresentationAccessLeaseWire._();
  @$core.pragma('dart2js:noInline')
  static PresentationAccessLeaseWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresentationAccessLeaseWire>(
          PresentationAccessLeaseWire.$_createMessage);
  static PresentationAccessLeaseWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get actorUserId => $_getN(0);
  @$pb.TagNumber(1)
  set actorUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasActorUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearActorUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get deviceId => $_getN(1);
  @$pb.TagNumber(2)
  set deviceId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  ProfilePresentationKey get key => $_getN(2);
  @$pb.TagNumber(3)
  set key(ProfilePresentationKey value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearKey() => $_clearField(3);
  @$pb.TagNumber(3)
  ProfilePresentationKey ensureKey() => $_ensure(2);

  @$pb.TagNumber(4)
  $fixnum.Int64 get profileRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set profileRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProfileRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearProfileRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get visibilityRevision => $_getI64(4);
  @$pb.TagNumber(5)
  set visibilityRevision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasVisibilityRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearVisibilityRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get contextRevision => $_getI64(5);
  @$pb.TagNumber(6)
  set contextRevision($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasContextRevision() => $_has(5);
  @$pb.TagNumber(6)
  void clearContextRevision() => $_clearField(6);

  @$pb.TagNumber(7)
  PresentationAuthorityVersionWire get authorityVersion => $_getN(6);
  @$pb.TagNumber(7)
  set authorityVersion(PresentationAuthorityVersionWire value) =>
      $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasAuthorityVersion() => $_has(6);
  @$pb.TagNumber(7)
  void clearAuthorityVersion() => $_clearField(7);
  @$pb.TagNumber(7)
  PresentationAuthorityVersionWire ensureAuthorityVersion() => $_ensure(6);

  @$pb.TagNumber(8)
  $fixnum.Int64 get observedAtMs => $_getI64(7);
  @$pb.TagNumber(8)
  set observedAtMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasObservedAtMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearObservedAtMs() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get validUntilMs => $_getI64(8);
  @$pb.TagNumber(9)
  set validUntilMs($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasValidUntilMs() => $_has(8);
  @$pb.TagNumber(9)
  void clearValidUntilMs() => $_clearField(9);
}

class GroupMemberPresentationWire extends $pb.GeneratedMessage {
  factory GroupMemberPresentationWire({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? userId,
    $core.String? groupNickname,
    $fixnum.Int64? revision,
  }) {
    final result = GroupMemberPresentationWire._();
    if (roomId != null) result.roomId = roomId;
    if (userId != null) result.userId = userId;
    if (groupNickname != null) result.groupNickname = groupNickname;
    if (revision != null) result.revision = revision;
    return result;
  }

  GroupMemberPresentationWire._();

  factory GroupMemberPresentationWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMemberPresentationWire()..mergeFromBuffer(data, registry);
  factory GroupMemberPresentationWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMemberPresentationWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupMemberPresentationWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: GroupMemberPresentationWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'groupNickname')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMemberPresentationWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMemberPresentationWire copyWith(
          void Function(GroupMemberPresentationWire) updates) =>
      super.copyWith(
              (message) => updates(message as GroupMemberPresentationWire))
          as GroupMemberPresentationWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GroupMemberPresentationWire() / GroupMemberPresentationWire.new instead')
  static GroupMemberPresentationWire create() =>
      GroupMemberPresentationWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      GroupMemberPresentationWire._();
  @$core.override
  GroupMemberPresentationWire createEmptyInstance() =>
      GroupMemberPresentationWire._();
  @$core.pragma('dart2js:noInline')
  static GroupMemberPresentationWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GroupMemberPresentationWire>(
          GroupMemberPresentationWire.$_createMessage);
  static GroupMemberPresentationWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get userId => $_getN(1);
  @$pb.TagNumber(2)
  set userId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get groupNickname => $_getSZ(2);
  @$pb.TagNumber(3)
  set groupNickname($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasGroupNickname() => $_has(2);
  @$pb.TagNumber(3)
  void clearGroupNickname() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get revision => $_getI64(3);
  @$pb.TagNumber(4)
  set revision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearRevision() => $_clearField(4);
}

class ContactAliasPresentationWire extends $pb.GeneratedMessage {
  factory ContactAliasPresentationWire({
    $core.List<$core.int>? ownerUserId,
    $core.List<$core.int>? targetUserId,
    $core.String? remarkName,
    $fixnum.Int64? revision,
  }) {
    final result = ContactAliasPresentationWire._();
    if (ownerUserId != null) result.ownerUserId = ownerUserId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (remarkName != null) result.remarkName = remarkName;
    if (revision != null) result.revision = revision;
    return result;
  }

  ContactAliasPresentationWire._();

  factory ContactAliasPresentationWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ContactAliasPresentationWire()..mergeFromBuffer(data, registry);
  factory ContactAliasPresentationWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ContactAliasPresentationWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ContactAliasPresentationWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ContactAliasPresentationWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'ownerUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'remarkName')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ContactAliasPresentationWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ContactAliasPresentationWire copyWith(
          void Function(ContactAliasPresentationWire) updates) =>
      super.copyWith(
              (message) => updates(message as ContactAliasPresentationWire))
          as ContactAliasPresentationWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ContactAliasPresentationWire() / ContactAliasPresentationWire.new instead')
  static ContactAliasPresentationWire create() =>
      ContactAliasPresentationWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      ContactAliasPresentationWire._();
  @$core.override
  ContactAliasPresentationWire createEmptyInstance() =>
      ContactAliasPresentationWire._();
  @$core.pragma('dart2js:noInline')
  static ContactAliasPresentationWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ContactAliasPresentationWire>(
          ContactAliasPresentationWire.$_createMessage);
  static ContactAliasPresentationWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get ownerUserId => $_getN(0);
  @$pb.TagNumber(1)
  set ownerUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOwnerUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearOwnerUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get remarkName => $_getSZ(2);
  @$pb.TagNumber(3)
  set remarkName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRemarkName() => $_has(2);
  @$pb.TagNumber(3)
  void clearRemarkName() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get revision => $_getI64(3);
  @$pb.TagNumber(4)
  set revision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearRevision() => $_clearField(4);
}

class ResourceTransferHeaderWire extends $pb.GeneratedMessage {
  factory ResourceTransferHeaderWire({
    $core.String? name,
    $core.String? value,
    ResourceTransferHeaderKindWire? kind,
  }) {
    final result = ResourceTransferHeaderWire._();
    if (name != null) result.name = name;
    if (value != null) result.value = value;
    if (kind != null) result.kind = kind;
    return result;
  }

  ResourceTransferHeaderWire._();

  factory ResourceTransferHeaderWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceTransferHeaderWire()..mergeFromBuffer(data, registry);
  factory ResourceTransferHeaderWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceTransferHeaderWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResourceTransferHeaderWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ResourceTransferHeaderWire.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOS(2, _omitFieldNames ? '' : 'value')
    ..aE<ResourceTransferHeaderKindWire>(3, _omitFieldNames ? '' : 'kind',
        enumValues: ResourceTransferHeaderKindWire.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceTransferHeaderWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceTransferHeaderWire copyWith(
          void Function(ResourceTransferHeaderWire) updates) =>
      super.copyWith(
              (message) => updates(message as ResourceTransferHeaderWire))
          as ResourceTransferHeaderWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResourceTransferHeaderWire() / ResourceTransferHeaderWire.new instead')
  static ResourceTransferHeaderWire create() => ResourceTransferHeaderWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      ResourceTransferHeaderWire._();
  @$core.override
  ResourceTransferHeaderWire createEmptyInstance() =>
      ResourceTransferHeaderWire._();
  @$core.pragma('dart2js:noInline')
  static ResourceTransferHeaderWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResourceTransferHeaderWire>(
          ResourceTransferHeaderWire.$_createMessage);
  static ResourceTransferHeaderWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get value => $_getSZ(1);
  @$pb.TagNumber(2)
  set value($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => $_clearField(2);

  @$pb.TagNumber(3)
  ResourceTransferHeaderKindWire get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(ResourceTransferHeaderKindWire value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);
}

class ResourceBackgroundDownloadAuthorizationWire extends $pb.GeneratedMessage {
  factory ResourceBackgroundDownloadAuthorizationWire({
    $core.List<$core.int>? id,
    $fixnum.Int64? expectedByteCount,
    $core.List<$core.int>? sha256Checksum,
    $fixnum.Int64? issuedAtMs,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = ResourceBackgroundDownloadAuthorizationWire._();
    if (id != null) result.id = id;
    if (expectedByteCount != null) result.expectedByteCount = expectedByteCount;
    if (sha256Checksum != null) result.sha256Checksum = sha256Checksum;
    if (issuedAtMs != null) result.issuedAtMs = issuedAtMs;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  ResourceBackgroundDownloadAuthorizationWire._();

  factory ResourceBackgroundDownloadAuthorizationWire.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceBackgroundDownloadAuthorizationWire()
        ..mergeFromBuffer(data, registry);
  factory ResourceBackgroundDownloadAuthorizationWire.fromJson(
          $core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceBackgroundDownloadAuthorizationWire()
        ..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResourceBackgroundDownloadAuthorizationWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          ResourceBackgroundDownloadAuthorizationWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'id', $pb.PbFieldType.OY)
    ..aInt64(2, _omitFieldNames ? '' : 'expectedByteCount')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'sha256Checksum', $pb.PbFieldType.OY)
    ..aInt64(4, _omitFieldNames ? '' : 'issuedAtMs')
    ..aInt64(5, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceBackgroundDownloadAuthorizationWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceBackgroundDownloadAuthorizationWire copyWith(
          void Function(ResourceBackgroundDownloadAuthorizationWire) updates) =>
      super.copyWith((message) =>
              updates(message as ResourceBackgroundDownloadAuthorizationWire))
          as ResourceBackgroundDownloadAuthorizationWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResourceBackgroundDownloadAuthorizationWire() / ResourceBackgroundDownloadAuthorizationWire.new instead')
  static ResourceBackgroundDownloadAuthorizationWire create() =>
      ResourceBackgroundDownloadAuthorizationWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      ResourceBackgroundDownloadAuthorizationWire._();
  @$core.override
  ResourceBackgroundDownloadAuthorizationWire createEmptyInstance() =>
      ResourceBackgroundDownloadAuthorizationWire._();
  @$core.pragma('dart2js:noInline')
  static ResourceBackgroundDownloadAuthorizationWire getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              ResourceBackgroundDownloadAuthorizationWire>(
          ResourceBackgroundDownloadAuthorizationWire.$_createMessage);
  static ResourceBackgroundDownloadAuthorizationWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get id => $_getN(0);
  @$pb.TagNumber(1)
  set id($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get expectedByteCount => $_getI64(1);
  @$pb.TagNumber(2)
  set expectedByteCount($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpectedByteCount() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpectedByteCount() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get sha256Checksum => $_getN(2);
  @$pb.TagNumber(3)
  set sha256Checksum($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSha256Checksum() => $_has(2);
  @$pb.TagNumber(3)
  void clearSha256Checksum() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get issuedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set issuedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasIssuedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearIssuedAtMs() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get expiresAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasExpiresAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearExpiresAtMs() => $_clearField(5);
}

class ResourceTransferPlanWire extends $pb.GeneratedMessage {
  factory ResourceTransferPlanWire({
    $core.int? version,
    ResourceTransferModeWire? mode,
    $core.String? url,
    $core.Iterable<ResourceTransferHeaderWire>? headers,
    $fixnum.Int64? expiresAtMs,
    $fixnum.Int64? expectedByteCount,
    $core.List<$core.int>? sha256Checksum,
    ResourceBackgroundDownloadAuthorizationWire?
        backgroundDownloadAuthorization,
  }) {
    final result = ResourceTransferPlanWire._();
    if (version != null) result.version = version;
    if (mode != null) result.mode = mode;
    if (url != null) result.url = url;
    if (headers != null) result.headers.addAll(headers);
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    if (expectedByteCount != null) result.expectedByteCount = expectedByteCount;
    if (sha256Checksum != null) result.sha256Checksum = sha256Checksum;
    if (backgroundDownloadAuthorization != null)
      result.backgroundDownloadAuthorization = backgroundDownloadAuthorization;
    return result;
  }

  ResourceTransferPlanWire._();

  factory ResourceTransferPlanWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceTransferPlanWire()..mergeFromBuffer(data, registry);
  factory ResourceTransferPlanWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceTransferPlanWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResourceTransferPlanWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ResourceTransferPlanWire.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'version', fieldType: $pb.PbFieldType.OU3)
    ..aE<ResourceTransferModeWire>(2, _omitFieldNames ? '' : 'mode',
        enumValues: ResourceTransferModeWire.values)
    ..aOS(3, _omitFieldNames ? '' : 'url')
    ..pPM<ResourceTransferHeaderWire>(4, _omitFieldNames ? '' : 'headers',
        subBuilder: ResourceTransferHeaderWire.$_createMessage)
    ..aInt64(5, _omitFieldNames ? '' : 'expiresAtMs')
    ..aInt64(6, _omitFieldNames ? '' : 'expectedByteCount')
    ..a<$core.List<$core.int>>(
        7, _omitFieldNames ? '' : 'sha256Checksum', $pb.PbFieldType.OY)
    ..aOM<ResourceBackgroundDownloadAuthorizationWire>(
        8, _omitFieldNames ? '' : 'backgroundDownloadAuthorization',
        subBuilder: ResourceBackgroundDownloadAuthorizationWire.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceTransferPlanWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceTransferPlanWire copyWith(
          void Function(ResourceTransferPlanWire) updates) =>
      super.copyWith((message) => updates(message as ResourceTransferPlanWire))
          as ResourceTransferPlanWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResourceTransferPlanWire() / ResourceTransferPlanWire.new instead')
  static ResourceTransferPlanWire create() => ResourceTransferPlanWire._();
  static $pb.GeneratedMessage $_createMessage() => ResourceTransferPlanWire._();
  @$core.override
  ResourceTransferPlanWire createEmptyInstance() =>
      ResourceTransferPlanWire._();
  @$core.pragma('dart2js:noInline')
  static ResourceTransferPlanWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResourceTransferPlanWire>(
          ResourceTransferPlanWire.$_createMessage);
  static ResourceTransferPlanWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get version => $_getIZ(0);
  @$pb.TagNumber(1)
  set version($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearVersion() => $_clearField(1);

  @$pb.TagNumber(2)
  ResourceTransferModeWire get mode => $_getN(1);
  @$pb.TagNumber(2)
  set mode(ResourceTransferModeWire value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMode() => $_has(1);
  @$pb.TagNumber(2)
  void clearMode() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get url => $_getSZ(2);
  @$pb.TagNumber(3)
  set url($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<ResourceTransferHeaderWire> get headers => $_getList(3);

  @$pb.TagNumber(5)
  $fixnum.Int64 get expiresAtMs => $_getI64(4);
  @$pb.TagNumber(5)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasExpiresAtMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearExpiresAtMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get expectedByteCount => $_getI64(5);
  @$pb.TagNumber(6)
  set expectedByteCount($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasExpectedByteCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearExpectedByteCount() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.List<$core.int> get sha256Checksum => $_getN(6);
  @$pb.TagNumber(7)
  set sha256Checksum($core.List<$core.int> value) => $_setBytes(6, value);
  @$pb.TagNumber(7)
  $core.bool hasSha256Checksum() => $_has(6);
  @$pb.TagNumber(7)
  void clearSha256Checksum() => $_clearField(7);

  @$pb.TagNumber(8)
  ResourceBackgroundDownloadAuthorizationWire
      get backgroundDownloadAuthorization => $_getN(7);
  @$pb.TagNumber(8)
  set backgroundDownloadAuthorization(
          ResourceBackgroundDownloadAuthorizationWire value) =>
      $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasBackgroundDownloadAuthorization() => $_has(7);
  @$pb.TagNumber(8)
  void clearBackgroundDownloadAuthorization() => $_clearField(8);
  @$pb.TagNumber(8)
  ResourceBackgroundDownloadAuthorizationWire
      ensureBackgroundDownloadAuthorization() => $_ensure(7);
}

class ResourceAvatarAccessWire extends $pb.GeneratedMessage {
  factory ResourceAvatarAccessWire({
    $core.List<$core.int>? mediaId,
    $core.String? variantId,
    $fixnum.Int64? version,
    $core.List<$core.int>? sha256Checksum,
    $fixnum.Int64? byteCount,
    ResourceTransferPlanWire? plan,
  }) {
    final result = ResourceAvatarAccessWire._();
    if (mediaId != null) result.mediaId = mediaId;
    if (variantId != null) result.variantId = variantId;
    if (version != null) result.version = version;
    if (sha256Checksum != null) result.sha256Checksum = sha256Checksum;
    if (byteCount != null) result.byteCount = byteCount;
    if (plan != null) result.plan = plan;
    return result;
  }

  ResourceAvatarAccessWire._();

  factory ResourceAvatarAccessWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceAvatarAccessWire()..mergeFromBuffer(data, registry);
  factory ResourceAvatarAccessWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResourceAvatarAccessWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResourceAvatarAccessWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ResourceAvatarAccessWire.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'mediaId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'variantId')
    ..aInt64(3, _omitFieldNames ? '' : 'version')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'sha256Checksum', $pb.PbFieldType.OY)
    ..aInt64(5, _omitFieldNames ? '' : 'byteCount')
    ..aOM<ResourceTransferPlanWire>(6, _omitFieldNames ? '' : 'plan',
        subBuilder: ResourceTransferPlanWire.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceAvatarAccessWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResourceAvatarAccessWire copyWith(
          void Function(ResourceAvatarAccessWire) updates) =>
      super.copyWith((message) => updates(message as ResourceAvatarAccessWire))
          as ResourceAvatarAccessWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResourceAvatarAccessWire() / ResourceAvatarAccessWire.new instead')
  static ResourceAvatarAccessWire create() => ResourceAvatarAccessWire._();
  static $pb.GeneratedMessage $_createMessage() => ResourceAvatarAccessWire._();
  @$core.override
  ResourceAvatarAccessWire createEmptyInstance() =>
      ResourceAvatarAccessWire._();
  @$core.pragma('dart2js:noInline')
  static ResourceAvatarAccessWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResourceAvatarAccessWire>(
          ResourceAvatarAccessWire.$_createMessage);
  static ResourceAvatarAccessWire? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get mediaId => $_getN(0);
  @$pb.TagNumber(1)
  set mediaId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMediaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMediaId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get variantId => $_getSZ(1);
  @$pb.TagNumber(2)
  set variantId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasVariantId() => $_has(1);
  @$pb.TagNumber(2)
  void clearVariantId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get version => $_getI64(2);
  @$pb.TagNumber(3)
  set version($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearVersion() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get sha256Checksum => $_getN(3);
  @$pb.TagNumber(4)
  set sha256Checksum($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSha256Checksum() => $_has(3);
  @$pb.TagNumber(4)
  void clearSha256Checksum() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get byteCount => $_getI64(4);
  @$pb.TagNumber(5)
  set byteCount($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasByteCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearByteCount() => $_clearField(5);

  @$pb.TagNumber(6)
  ResourceTransferPlanWire get plan => $_getN(5);
  @$pb.TagNumber(6)
  set plan(ResourceTransferPlanWire value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasPlan() => $_has(5);
  @$pb.TagNumber(6)
  void clearPlan() => $_clearField(6);
  @$pb.TagNumber(6)
  ResourceTransferPlanWire ensurePlan() => $_ensure(5);
}

class AuthorizedProfilePresentationEntryWire extends $pb.GeneratedMessage {
  factory AuthorizedProfilePresentationEntryWire({
    ProfileViewWire? view,
    PresentationAccessLeaseWire? lease,
    GroupMemberPresentationWire? groupMember,
    ContactAliasPresentationWire? contactAlias,
    ResourceAvatarAccessWire? avatar,
  }) {
    final result = AuthorizedProfilePresentationEntryWire._();
    if (view != null) result.view = view;
    if (lease != null) result.lease = lease;
    if (groupMember != null) result.groupMember = groupMember;
    if (contactAlias != null) result.contactAlias = contactAlias;
    if (avatar != null) result.avatar = avatar;
    return result;
  }

  AuthorizedProfilePresentationEntryWire._();

  factory AuthorizedProfilePresentationEntryWire.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorizedProfilePresentationEntryWire()..mergeFromBuffer(data, registry);
  factory AuthorizedProfilePresentationEntryWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorizedProfilePresentationEntryWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorizedProfilePresentationEntryWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          AuthorizedProfilePresentationEntryWire.$_createMessage)
    ..aOM<ProfileViewWire>(1, _omitFieldNames ? '' : 'view',
        subBuilder: ProfileViewWire.$_createMessage)
    ..aOM<PresentationAccessLeaseWire>(2, _omitFieldNames ? '' : 'lease',
        subBuilder: PresentationAccessLeaseWire.$_createMessage)
    ..aOM<GroupMemberPresentationWire>(3, _omitFieldNames ? '' : 'groupMember',
        subBuilder: GroupMemberPresentationWire.$_createMessage)
    ..aOM<ContactAliasPresentationWire>(
        4, _omitFieldNames ? '' : 'contactAlias',
        subBuilder: ContactAliasPresentationWire.$_createMessage)
    ..aOM<ResourceAvatarAccessWire>(5, _omitFieldNames ? '' : 'avatar',
        subBuilder: ResourceAvatarAccessWire.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorizedProfilePresentationEntryWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorizedProfilePresentationEntryWire copyWith(
          void Function(AuthorizedProfilePresentationEntryWire) updates) =>
      super.copyWith((message) =>
              updates(message as AuthorizedProfilePresentationEntryWire))
          as AuthorizedProfilePresentationEntryWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorizedProfilePresentationEntryWire() / AuthorizedProfilePresentationEntryWire.new instead')
  static AuthorizedProfilePresentationEntryWire create() =>
      AuthorizedProfilePresentationEntryWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      AuthorizedProfilePresentationEntryWire._();
  @$core.override
  AuthorizedProfilePresentationEntryWire createEmptyInstance() =>
      AuthorizedProfilePresentationEntryWire._();
  @$core.pragma('dart2js:noInline')
  static AuthorizedProfilePresentationEntryWire getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              AuthorizedProfilePresentationEntryWire>(
          AuthorizedProfilePresentationEntryWire.$_createMessage);
  static AuthorizedProfilePresentationEntryWire? _defaultInstance;

  @$pb.TagNumber(1)
  ProfileViewWire get view => $_getN(0);
  @$pb.TagNumber(1)
  set view(ProfileViewWire value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasView() => $_has(0);
  @$pb.TagNumber(1)
  void clearView() => $_clearField(1);
  @$pb.TagNumber(1)
  ProfileViewWire ensureView() => $_ensure(0);

  @$pb.TagNumber(2)
  PresentationAccessLeaseWire get lease => $_getN(1);
  @$pb.TagNumber(2)
  set lease(PresentationAccessLeaseWire value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasLease() => $_has(1);
  @$pb.TagNumber(2)
  void clearLease() => $_clearField(2);
  @$pb.TagNumber(2)
  PresentationAccessLeaseWire ensureLease() => $_ensure(1);

  @$pb.TagNumber(3)
  GroupMemberPresentationWire get groupMember => $_getN(2);
  @$pb.TagNumber(3)
  set groupMember(GroupMemberPresentationWire value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasGroupMember() => $_has(2);
  @$pb.TagNumber(3)
  void clearGroupMember() => $_clearField(3);
  @$pb.TagNumber(3)
  GroupMemberPresentationWire ensureGroupMember() => $_ensure(2);

  @$pb.TagNumber(4)
  ContactAliasPresentationWire get contactAlias => $_getN(3);
  @$pb.TagNumber(4)
  set contactAlias(ContactAliasPresentationWire value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasContactAlias() => $_has(3);
  @$pb.TagNumber(4)
  void clearContactAlias() => $_clearField(4);
  @$pb.TagNumber(4)
  ContactAliasPresentationWire ensureContactAlias() => $_ensure(3);

  @$pb.TagNumber(5)
  ResourceAvatarAccessWire get avatar => $_getN(4);
  @$pb.TagNumber(5)
  set avatar(ResourceAvatarAccessWire value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasAvatar() => $_has(4);
  @$pb.TagNumber(5)
  void clearAvatar() => $_clearField(5);
  @$pb.TagNumber(5)
  ResourceAvatarAccessWire ensureAvatar() => $_ensure(4);
}

class PresentationDenialWire extends $pb.GeneratedMessage {
  factory PresentationDenialWire({
    ProfilePresentationKey? key,
    PresentationAuthorityVersionWire? authorityVersion,
  }) {
    final result = PresentationDenialWire._();
    if (key != null) result.key = key;
    if (authorityVersion != null) result.authorityVersion = authorityVersion;
    return result;
  }

  PresentationDenialWire._();

  factory PresentationDenialWire.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentationDenialWire()..mergeFromBuffer(data, registry);
  factory PresentationDenialWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentationDenialWire()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresentationDenialWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresentationDenialWire.$_createMessage)
    ..aOM<ProfilePresentationKey>(1, _omitFieldNames ? '' : 'key',
        subBuilder: ProfilePresentationKey.$_createMessage)
    ..aOM<PresentationAuthorityVersionWire>(
        2, _omitFieldNames ? '' : 'authorityVersion',
        subBuilder: PresentationAuthorityVersionWire.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentationDenialWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentationDenialWire copyWith(
          void Function(PresentationDenialWire) updates) =>
      super.copyWith((message) => updates(message as PresentationDenialWire))
          as PresentationDenialWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PresentationDenialWire() / PresentationDenialWire.new instead')
  static PresentationDenialWire create() => PresentationDenialWire._();
  static $pb.GeneratedMessage $_createMessage() => PresentationDenialWire._();
  @$core.override
  PresentationDenialWire createEmptyInstance() => PresentationDenialWire._();
  @$core.pragma('dart2js:noInline')
  static PresentationDenialWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresentationDenialWire>(
          PresentationDenialWire.$_createMessage);
  static PresentationDenialWire? _defaultInstance;

  @$pb.TagNumber(1)
  ProfilePresentationKey get key => $_getN(0);
  @$pb.TagNumber(1)
  set key(ProfilePresentationKey value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);
  @$pb.TagNumber(1)
  ProfilePresentationKey ensureKey() => $_ensure(0);

  @$pb.TagNumber(2)
  PresentationAuthorityVersionWire get authorityVersion => $_getN(1);
  @$pb.TagNumber(2)
  set authorityVersion(PresentationAuthorityVersionWire value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAuthorityVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearAuthorityVersion() => $_clearField(2);
  @$pb.TagNumber(2)
  PresentationAuthorityVersionWire ensureAuthorityVersion() => $_ensure(1);
}

enum ProfilePresentationBatchEntryWire_Entry {
  presentation,
  unavailable,
  retryable,
  notSet
}

class ProfilePresentationBatchEntryWire extends $pb.GeneratedMessage {
  factory ProfilePresentationBatchEntryWire({
    AuthorizedProfilePresentationEntryWire? presentation,
    PresentationDenialWire? unavailable,
    ProfilePresentationKey? retryable,
  }) {
    final result = ProfilePresentationBatchEntryWire._();
    if (presentation != null) result.presentation = presentation;
    if (unavailable != null) result.unavailable = unavailable;
    if (retryable != null) result.retryable = retryable;
    return result;
  }

  ProfilePresentationBatchEntryWire._();

  factory ProfilePresentationBatchEntryWire.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProfilePresentationBatchEntryWire()..mergeFromBuffer(data, registry);
  factory ProfilePresentationBatchEntryWire.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProfilePresentationBatchEntryWire()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ProfilePresentationBatchEntryWire_Entry>
      _ProfilePresentationBatchEntryWire_EntryByTag = {
    1: ProfilePresentationBatchEntryWire_Entry.presentation,
    2: ProfilePresentationBatchEntryWire_Entry.unavailable,
    3: ProfilePresentationBatchEntryWire_Entry.retryable,
    0: ProfilePresentationBatchEntryWire_Entry.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProfilePresentationBatchEntryWire',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ProfilePresentationBatchEntryWire.$_createMessage)
    ..oo(0, [1, 2, 3])
    ..aOM<AuthorizedProfilePresentationEntryWire>(
        1, _omitFieldNames ? '' : 'presentation',
        subBuilder: AuthorizedProfilePresentationEntryWire.$_createMessage)
    ..aOM<PresentationDenialWire>(2, _omitFieldNames ? '' : 'unavailable',
        subBuilder: PresentationDenialWire.$_createMessage)
    ..aOM<ProfilePresentationKey>(3, _omitFieldNames ? '' : 'retryable',
        subBuilder: ProfilePresentationKey.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProfilePresentationBatchEntryWire clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProfilePresentationBatchEntryWire copyWith(
          void Function(ProfilePresentationBatchEntryWire) updates) =>
      super.copyWith((message) =>
              updates(message as ProfilePresentationBatchEntryWire))
          as ProfilePresentationBatchEntryWire;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ProfilePresentationBatchEntryWire() / ProfilePresentationBatchEntryWire.new instead')
  static ProfilePresentationBatchEntryWire create() =>
      ProfilePresentationBatchEntryWire._();
  static $pb.GeneratedMessage $_createMessage() =>
      ProfilePresentationBatchEntryWire._();
  @$core.override
  ProfilePresentationBatchEntryWire createEmptyInstance() =>
      ProfilePresentationBatchEntryWire._();
  @$core.pragma('dart2js:noInline')
  static ProfilePresentationBatchEntryWire getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ProfilePresentationBatchEntryWire>(
          ProfilePresentationBatchEntryWire.$_createMessage);
  static ProfilePresentationBatchEntryWire? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  ProfilePresentationBatchEntryWire_Entry whichEntry() =>
      _ProfilePresentationBatchEntryWire_EntryByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearEntry() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  AuthorizedProfilePresentationEntryWire get presentation => $_getN(0);
  @$pb.TagNumber(1)
  set presentation(AuthorizedProfilePresentationEntryWire value) =>
      $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPresentation() => $_has(0);
  @$pb.TagNumber(1)
  void clearPresentation() => $_clearField(1);
  @$pb.TagNumber(1)
  AuthorizedProfilePresentationEntryWire ensurePresentation() => $_ensure(0);

  @$pb.TagNumber(2)
  PresentationDenialWire get unavailable => $_getN(1);
  @$pb.TagNumber(2)
  set unavailable(PresentationDenialWire value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasUnavailable() => $_has(1);
  @$pb.TagNumber(2)
  void clearUnavailable() => $_clearField(2);
  @$pb.TagNumber(2)
  PresentationDenialWire ensureUnavailable() => $_ensure(1);

  @$pb.TagNumber(3)
  ProfilePresentationKey get retryable => $_getN(2);
  @$pb.TagNumber(3)
  set retryable(ProfilePresentationKey value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasRetryable() => $_has(2);
  @$pb.TagNumber(3)
  void clearRetryable() => $_clearField(3);
  @$pb.TagNumber(3)
  ProfilePresentationKey ensureRetryable() => $_ensure(2);
}

class AuthorPresentationDelta extends $pb.GeneratedMessage {
  factory AuthorPresentationDelta({
    $core.List<$core.int>? streamId,
    $core.List<$core.int>? viewId,
    $fixnum.Int64? sequence,
    $fixnum.Int64? serverViewAgeMs,
    $core.List<$core.int>? actorUserId,
    $core.List<$core.int>? deviceId,
    $fixnum.Int64? serverNowMs,
    $core.Iterable<ProfilePresentationBatchEntryWire>? results,
    $fixnum.Int64? retryAfterMs,
  }) {
    final result = AuthorPresentationDelta._();
    if (streamId != null) result.streamId = streamId;
    if (viewId != null) result.viewId = viewId;
    if (sequence != null) result.sequence = sequence;
    if (serverViewAgeMs != null) result.serverViewAgeMs = serverViewAgeMs;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (deviceId != null) result.deviceId = deviceId;
    if (serverNowMs != null) result.serverNowMs = serverNowMs;
    if (results != null) result.results.addAll(results);
    if (retryAfterMs != null) result.retryAfterMs = retryAfterMs;
    return result;
  }

  AuthorPresentationDelta._();

  factory AuthorPresentationDelta.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationDelta()..mergeFromBuffer(data, registry);
  factory AuthorPresentationDelta.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationDelta()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorPresentationDelta',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AuthorPresentationDelta.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'streamId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'viewId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'sequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'serverViewAgeMs')
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'deviceId', $pb.PbFieldType.OY)
    ..aInt64(7, _omitFieldNames ? '' : 'serverNowMs')
    ..pPM<ProfilePresentationBatchEntryWire>(
        8, _omitFieldNames ? '' : 'results',
        subBuilder: ProfilePresentationBatchEntryWire.$_createMessage)
    ..aInt64(9, _omitFieldNames ? '' : 'retryAfterMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationDelta clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationDelta copyWith(
          void Function(AuthorPresentationDelta) updates) =>
      super.copyWith((message) => updates(message as AuthorPresentationDelta))
          as AuthorPresentationDelta;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorPresentationDelta() / AuthorPresentationDelta.new instead')
  static AuthorPresentationDelta create() => AuthorPresentationDelta._();
  static $pb.GeneratedMessage $_createMessage() => AuthorPresentationDelta._();
  @$core.override
  AuthorPresentationDelta createEmptyInstance() => AuthorPresentationDelta._();
  @$core.pragma('dart2js:noInline')
  static AuthorPresentationDelta getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorPresentationDelta>(
          AuthorPresentationDelta.$_createMessage);
  static AuthorPresentationDelta? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get streamId => $_getN(0);
  @$pb.TagNumber(1)
  set streamId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewId => $_getN(1);
  @$pb.TagNumber(2)
  set viewId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get sequence => $_getI64(2);
  @$pb.TagNumber(3)
  set sequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get serverViewAgeMs => $_getI64(3);
  @$pb.TagNumber(4)
  set serverViewAgeMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasServerViewAgeMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearServerViewAgeMs() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get actorUserId => $_getN(4);
  @$pb.TagNumber(5)
  set actorUserId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasActorUserId() => $_has(4);
  @$pb.TagNumber(5)
  void clearActorUserId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.List<$core.int> get deviceId => $_getN(5);
  @$pb.TagNumber(6)
  set deviceId($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDeviceId() => $_has(5);
  @$pb.TagNumber(6)
  void clearDeviceId() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get serverNowMs => $_getI64(6);
  @$pb.TagNumber(7)
  set serverNowMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasServerNowMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearServerNowMs() => $_clearField(7);

  @$pb.TagNumber(8)
  $pb.PbList<ProfilePresentationBatchEntryWire> get results => $_getList(7);

  @$pb.TagNumber(9)
  $fixnum.Int64 get retryAfterMs => $_getI64(8);
  @$pb.TagNumber(9)
  set retryAfterMs($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRetryAfterMs() => $_has(8);
  @$pb.TagNumber(9)
  void clearRetryAfterMs() => $_clearField(9);
}

class AuthorPresentationStart extends $pb.GeneratedMessage {
  factory AuthorPresentationStart({
    $core.List<$core.int>? streamId,
    $core.List<$core.int>? viewId,
    $core.Iterable<$core.List<$core.int>>? messageRoomIds,
  }) {
    final result = AuthorPresentationStart._();
    if (streamId != null) result.streamId = streamId;
    if (viewId != null) result.viewId = viewId;
    if (messageRoomIds != null) result.messageRoomIds.addAll(messageRoomIds);
    return result;
  }

  AuthorPresentationStart._();

  factory AuthorPresentationStart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationStart()..mergeFromBuffer(data, registry);
  factory AuthorPresentationStart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationStart()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorPresentationStart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AuthorPresentationStart.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'streamId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'viewId', $pb.PbFieldType.OY)
    ..p<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'messageRoomIds', $pb.PbFieldType.PY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationStart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationStart copyWith(
          void Function(AuthorPresentationStart) updates) =>
      super.copyWith((message) => updates(message as AuthorPresentationStart))
          as AuthorPresentationStart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorPresentationStart() / AuthorPresentationStart.new instead')
  static AuthorPresentationStart create() => AuthorPresentationStart._();
  static $pb.GeneratedMessage $_createMessage() => AuthorPresentationStart._();
  @$core.override
  AuthorPresentationStart createEmptyInstance() => AuthorPresentationStart._();
  @$core.pragma('dart2js:noInline')
  static AuthorPresentationStart getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorPresentationStart>(
          AuthorPresentationStart.$_createMessage);
  static AuthorPresentationStart? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get streamId => $_getN(0);
  @$pb.TagNumber(1)
  set streamId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewId => $_getN(1);
  @$pb.TagNumber(2)
  set viewId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewId() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.List<$core.int>> get messageRoomIds => $_getList(2);
}

class AuthorPresentationReceipt extends $pb.GeneratedMessage {
  factory AuthorPresentationReceipt({
    $core.List<$core.int>? streamId,
    $core.List<$core.int>? viewId,
    $fixnum.Int64? sequence,
    $core.Iterable<ProfilePresentationKey>? keys,
    $core.int? minimumRemainingMilliseconds,
  }) {
    final result = AuthorPresentationReceipt._();
    if (streamId != null) result.streamId = streamId;
    if (viewId != null) result.viewId = viewId;
    if (sequence != null) result.sequence = sequence;
    if (keys != null) result.keys.addAll(keys);
    if (minimumRemainingMilliseconds != null)
      result.minimumRemainingMilliseconds = minimumRemainingMilliseconds;
    return result;
  }

  AuthorPresentationReceipt._();

  factory AuthorPresentationReceipt.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationReceipt()..mergeFromBuffer(data, registry);
  factory AuthorPresentationReceipt.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationReceipt()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorPresentationReceipt',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AuthorPresentationReceipt.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'streamId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'viewId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'sequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<ProfilePresentationKey>(4, _omitFieldNames ? '' : 'keys',
        subBuilder: ProfilePresentationKey.$_createMessage)
    ..aI(5, _omitFieldNames ? '' : 'minimumRemainingMilliseconds',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationReceipt clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationReceipt copyWith(
          void Function(AuthorPresentationReceipt) updates) =>
      super.copyWith((message) => updates(message as AuthorPresentationReceipt))
          as AuthorPresentationReceipt;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorPresentationReceipt() / AuthorPresentationReceipt.new instead')
  static AuthorPresentationReceipt create() => AuthorPresentationReceipt._();
  static $pb.GeneratedMessage $_createMessage() =>
      AuthorPresentationReceipt._();
  @$core.override
  AuthorPresentationReceipt createEmptyInstance() =>
      AuthorPresentationReceipt._();
  @$core.pragma('dart2js:noInline')
  static AuthorPresentationReceipt getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorPresentationReceipt>(
          AuthorPresentationReceipt.$_createMessage);
  static AuthorPresentationReceipt? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get streamId => $_getN(0);
  @$pb.TagNumber(1)
  set streamId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewId => $_getN(1);
  @$pb.TagNumber(2)
  set viewId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get sequence => $_getI64(2);
  @$pb.TagNumber(3)
  set sequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<ProfilePresentationKey> get keys => $_getList(3);

  @$pb.TagNumber(5)
  $core.int get minimumRemainingMilliseconds => $_getIZ(4);
  @$pb.TagNumber(5)
  set minimumRemainingMilliseconds($core.int value) =>
      $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMinimumRemainingMilliseconds() => $_has(4);
  @$pb.TagNumber(5)
  void clearMinimumRemainingMilliseconds() => $_clearField(5);
}

class AuthorPresentationInterests extends $pb.GeneratedMessage {
  factory AuthorPresentationInterests({
    $core.List<$core.int>? streamId,
    $core.List<$core.int>? viewId,
    $fixnum.Int64? sequence,
    $core.Iterable<ProfilePresentationKey>? keys,
  }) {
    final result = AuthorPresentationInterests._();
    if (streamId != null) result.streamId = streamId;
    if (viewId != null) result.viewId = viewId;
    if (sequence != null) result.sequence = sequence;
    if (keys != null) result.keys.addAll(keys);
    return result;
  }

  AuthorPresentationInterests._();

  factory AuthorPresentationInterests.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationInterests()..mergeFromBuffer(data, registry);
  factory AuthorPresentationInterests.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationInterests()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorPresentationInterests',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AuthorPresentationInterests.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'streamId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'viewId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'sequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<ProfilePresentationKey>(4, _omitFieldNames ? '' : 'keys',
        subBuilder: ProfilePresentationKey.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationInterests clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationInterests copyWith(
          void Function(AuthorPresentationInterests) updates) =>
      super.copyWith(
              (message) => updates(message as AuthorPresentationInterests))
          as AuthorPresentationInterests;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorPresentationInterests() / AuthorPresentationInterests.new instead')
  static AuthorPresentationInterests create() =>
      AuthorPresentationInterests._();
  static $pb.GeneratedMessage $_createMessage() =>
      AuthorPresentationInterests._();
  @$core.override
  AuthorPresentationInterests createEmptyInstance() =>
      AuthorPresentationInterests._();
  @$core.pragma('dart2js:noInline')
  static AuthorPresentationInterests getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorPresentationInterests>(
          AuthorPresentationInterests.$_createMessage);
  static AuthorPresentationInterests? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get streamId => $_getN(0);
  @$pb.TagNumber(1)
  set streamId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewId => $_getN(1);
  @$pb.TagNumber(2)
  set viewId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get sequence => $_getI64(2);
  @$pb.TagNumber(3)
  set sequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<ProfilePresentationKey> get keys => $_getList(3);
}

class AuthorPresentationEnd extends $pb.GeneratedMessage {
  factory AuthorPresentationEnd({
    $core.List<$core.int>? streamId,
    $core.List<$core.int>? viewId,
  }) {
    final result = AuthorPresentationEnd._();
    if (streamId != null) result.streamId = streamId;
    if (viewId != null) result.viewId = viewId;
    return result;
  }

  AuthorPresentationEnd._();

  factory AuthorPresentationEnd.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationEnd()..mergeFromBuffer(data, registry);
  factory AuthorPresentationEnd.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationEnd()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorPresentationEnd',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AuthorPresentationEnd.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'streamId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'viewId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationEnd clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationEnd copyWith(
          void Function(AuthorPresentationEnd) updates) =>
      super.copyWith((message) => updates(message as AuthorPresentationEnd))
          as AuthorPresentationEnd;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorPresentationEnd() / AuthorPresentationEnd.new instead')
  static AuthorPresentationEnd create() => AuthorPresentationEnd._();
  static $pb.GeneratedMessage $_createMessage() => AuthorPresentationEnd._();
  @$core.override
  AuthorPresentationEnd createEmptyInstance() => AuthorPresentationEnd._();
  @$core.pragma('dart2js:noInline')
  static AuthorPresentationEnd getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorPresentationEnd>(
          AuthorPresentationEnd.$_createMessage);
  static AuthorPresentationEnd? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get streamId => $_getN(0);
  @$pb.TagNumber(1)
  set streamId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewId => $_getN(1);
  @$pb.TagNumber(2)
  set viewId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewId() => $_clearField(2);
}

class AuthorPresentationEnded extends $pb.GeneratedMessage {
  factory AuthorPresentationEnded({
    $core.List<$core.int>? streamId,
    $core.List<$core.int>? viewId,
  }) {
    final result = AuthorPresentationEnded._();
    if (streamId != null) result.streamId = streamId;
    if (viewId != null) result.viewId = viewId;
    return result;
  }

  AuthorPresentationEnded._();

  factory AuthorPresentationEnded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationEnded()..mergeFromBuffer(data, registry);
  factory AuthorPresentationEnded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorPresentationEnded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorPresentationEnded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: AuthorPresentationEnded.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'streamId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'viewId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationEnded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorPresentationEnded copyWith(
          void Function(AuthorPresentationEnded) updates) =>
      super.copyWith((message) => updates(message as AuthorPresentationEnded))
          as AuthorPresentationEnded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorPresentationEnded() / AuthorPresentationEnded.new instead')
  static AuthorPresentationEnded create() => AuthorPresentationEnded._();
  static $pb.GeneratedMessage $_createMessage() => AuthorPresentationEnded._();
  @$core.override
  AuthorPresentationEnded createEmptyInstance() => AuthorPresentationEnded._();
  @$core.pragma('dart2js:noInline')
  static AuthorPresentationEnded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorPresentationEnded>(
          AuthorPresentationEnded.$_createMessage);
  static AuthorPresentationEnded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get streamId => $_getN(0);
  @$pb.TagNumber(1)
  set streamId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get viewId => $_getN(1);
  @$pb.TagNumber(2)
  set viewId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewId() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewId() => $_clearField(2);
}

class StrangerMessagePermissionSet extends $pb.GeneratedMessage {
  factory StrangerMessagePermissionSet({
    StrangerMessagePermission? permission,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = StrangerMessagePermissionSet._();
    if (permission != null) result.permission = permission;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  StrangerMessagePermissionSet._();

  factory StrangerMessagePermissionSet.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StrangerMessagePermissionSet()..mergeFromBuffer(data, registry);
  factory StrangerMessagePermissionSet.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StrangerMessagePermissionSet()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StrangerMessagePermissionSet',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: StrangerMessagePermissionSet.$_createMessage)
    ..aE<StrangerMessagePermission>(1, _omitFieldNames ? '' : 'permission',
        enumValues: StrangerMessagePermission.values)
    ..aInt64(2, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StrangerMessagePermissionSet clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StrangerMessagePermissionSet copyWith(
          void Function(StrangerMessagePermissionSet) updates) =>
      super.copyWith(
              (message) => updates(message as StrangerMessagePermissionSet))
          as StrangerMessagePermissionSet;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use StrangerMessagePermissionSet() / StrangerMessagePermissionSet.new instead')
  static StrangerMessagePermissionSet create() =>
      StrangerMessagePermissionSet._();
  static $pb.GeneratedMessage $_createMessage() =>
      StrangerMessagePermissionSet._();
  @$core.override
  StrangerMessagePermissionSet createEmptyInstance() =>
      StrangerMessagePermissionSet._();
  @$core.pragma('dart2js:noInline')
  static StrangerMessagePermissionSet getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StrangerMessagePermissionSet>(
          StrangerMessagePermissionSet.$_createMessage);
  static StrangerMessagePermissionSet? _defaultInstance;

  @$pb.TagNumber(1)
  StrangerMessagePermission get permission => $_getN(0);
  @$pb.TagNumber(1)
  set permission(StrangerMessagePermission value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPermission() => $_has(0);
  @$pb.TagNumber(1)
  void clearPermission() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get updatedAtMs => $_getI64(1);
  @$pb.TagNumber(2)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUpdatedAtMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearUpdatedAtMs() => $_clearField(2);
}

class UserAddPermissionSet extends $pb.GeneratedMessage {
  factory UserAddPermissionSet({
    UserAddPermission? permission,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = UserAddPermissionSet._();
    if (permission != null) result.permission = permission;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  UserAddPermissionSet._();

  factory UserAddPermissionSet.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserAddPermissionSet()..mergeFromBuffer(data, registry);
  factory UserAddPermissionSet.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserAddPermissionSet()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserAddPermissionSet',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UserAddPermissionSet.$_createMessage)
    ..aE<UserAddPermission>(1, _omitFieldNames ? '' : 'permission',
        enumValues: UserAddPermission.values)
    ..aInt64(2, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserAddPermissionSet clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserAddPermissionSet copyWith(void Function(UserAddPermissionSet) updates) =>
      super.copyWith((message) => updates(message as UserAddPermissionSet))
          as UserAddPermissionSet;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UserAddPermissionSet() / UserAddPermissionSet.new instead')
  static UserAddPermissionSet create() => UserAddPermissionSet._();
  static $pb.GeneratedMessage $_createMessage() => UserAddPermissionSet._();
  @$core.override
  UserAddPermissionSet createEmptyInstance() => UserAddPermissionSet._();
  @$core.pragma('dart2js:noInline')
  static UserAddPermissionSet getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UserAddPermissionSet>(
          UserAddPermissionSet.$_createMessage);
  static UserAddPermissionSet? _defaultInstance;

  @$pb.TagNumber(1)
  UserAddPermission get permission => $_getN(0);
  @$pb.TagNumber(1)
  set permission(UserAddPermission value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPermission() => $_has(0);
  @$pb.TagNumber(1)
  void clearPermission() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get updatedAtMs => $_getI64(1);
  @$pb.TagNumber(2)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUpdatedAtMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearUpdatedAtMs() => $_clearField(2);
}

class ReadReceiptPreferencesSet extends $pb.GeneratedMessage {
  factory ReadReceiptPreferencesSet({
    $core.bool? allowsDirectReadReceipts,
    $core.bool? allowsGroupReadReceipts,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = ReadReceiptPreferencesSet._();
    if (allowsDirectReadReceipts != null)
      result.allowsDirectReadReceipts = allowsDirectReadReceipts;
    if (allowsGroupReadReceipts != null)
      result.allowsGroupReadReceipts = allowsGroupReadReceipts;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  ReadReceiptPreferencesSet._();

  factory ReadReceiptPreferencesSet.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptPreferencesSet()..mergeFromBuffer(data, registry);
  factory ReadReceiptPreferencesSet.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptPreferencesSet()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReadReceiptPreferencesSet',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ReadReceiptPreferencesSet.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'allowsDirectReadReceipts')
    ..aOB(2, _omitFieldNames ? '' : 'allowsGroupReadReceipts')
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptPreferencesSet clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptPreferencesSet copyWith(
          void Function(ReadReceiptPreferencesSet) updates) =>
      super.copyWith((message) => updates(message as ReadReceiptPreferencesSet))
          as ReadReceiptPreferencesSet;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReadReceiptPreferencesSet() / ReadReceiptPreferencesSet.new instead')
  static ReadReceiptPreferencesSet create() => ReadReceiptPreferencesSet._();
  static $pb.GeneratedMessage $_createMessage() =>
      ReadReceiptPreferencesSet._();
  @$core.override
  ReadReceiptPreferencesSet createEmptyInstance() =>
      ReadReceiptPreferencesSet._();
  @$core.pragma('dart2js:noInline')
  static ReadReceiptPreferencesSet getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReadReceiptPreferencesSet>(
          ReadReceiptPreferencesSet.$_createMessage);
  static ReadReceiptPreferencesSet? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get allowsDirectReadReceipts => $_getBF(0);
  @$pb.TagNumber(1)
  set allowsDirectReadReceipts($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAllowsDirectReadReceipts() => $_has(0);
  @$pb.TagNumber(1)
  void clearAllowsDirectReadReceipts() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allowsGroupReadReceipts => $_getBF(1);
  @$pb.TagNumber(2)
  set allowsGroupReadReceipts($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllowsGroupReadReceipts() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllowsGroupReadReceipts() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAtMs() => $_clearField(3);
}

class ListReadReceiptReaders extends $pb.GeneratedMessage {
  factory ListReadReceiptReaders({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $core.String? cursor,
    $core.int? pageSize,
  }) {
    final result = ListReadReceiptReaders._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (cursor != null) result.cursor = cursor;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  ListReadReceiptReaders._();

  factory ListReadReceiptReaders.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListReadReceiptReaders()..mergeFromBuffer(data, registry);
  factory ListReadReceiptReaders.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListReadReceiptReaders()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListReadReceiptReaders',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ListReadReceiptReaders.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'cursor')
    ..aI(4, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListReadReceiptReaders clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListReadReceiptReaders copyWith(
          void Function(ListReadReceiptReaders) updates) =>
      super.copyWith((message) => updates(message as ListReadReceiptReaders))
          as ListReadReceiptReaders;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListReadReceiptReaders() / ListReadReceiptReaders.new instead')
  static ListReadReceiptReaders create() => ListReadReceiptReaders._();
  static $pb.GeneratedMessage $_createMessage() => ListReadReceiptReaders._();
  @$core.override
  ListReadReceiptReaders createEmptyInstance() => ListReadReceiptReaders._();
  @$core.pragma('dart2js:noInline')
  static ListReadReceiptReaders getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListReadReceiptReaders>(
          ListReadReceiptReaders.$_createMessage);
  static ListReadReceiptReaders? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get cursor => $_getSZ(2);
  @$pb.TagNumber(3)
  set cursor($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCursor() => $_has(2);
  @$pb.TagNumber(3)
  void clearCursor() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get pageSize => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageSize($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageSize() => $_clearField(4);
}

class ReadReceiptReader extends $pb.GeneratedMessage {
  factory ReadReceiptReader({
    $core.List<$core.int>? userId,
  }) {
    final result = ReadReceiptReader._();
    if (userId != null) result.userId = userId;
    return result;
  }

  ReadReceiptReader._();

  factory ReadReceiptReader.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptReader()..mergeFromBuffer(data, registry);
  factory ReadReceiptReader.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptReader()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReadReceiptReader',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ReadReceiptReader.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptReader clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptReader copyWith(void Function(ReadReceiptReader) updates) =>
      super.copyWith((message) => updates(message as ReadReceiptReader))
          as ReadReceiptReader;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ReadReceiptReader() / ReadReceiptReader.new instead')
  static ReadReceiptReader create() => ReadReceiptReader._();
  static $pb.GeneratedMessage $_createMessage() => ReadReceiptReader._();
  @$core.override
  ReadReceiptReader createEmptyInstance() => ReadReceiptReader._();
  @$core.pragma('dart2js:noInline')
  static ReadReceiptReader getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ReadReceiptReader>(
          ReadReceiptReader.$_createMessage);
  static ReadReceiptReader? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);
}

class ReadReceiptReadersPage extends $pb.GeneratedMessage {
  factory ReadReceiptReadersPage({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? messageId,
    $core.Iterable<ReadReceiptReader>? readers,
    $core.String? nextCursor,
  }) {
    final result = ReadReceiptReadersPage._();
    if (roomId != null) result.roomId = roomId;
    if (messageId != null) result.messageId = messageId;
    if (readers != null) result.readers.addAll(readers);
    if (nextCursor != null) result.nextCursor = nextCursor;
    return result;
  }

  ReadReceiptReadersPage._();

  factory ReadReceiptReadersPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptReadersPage()..mergeFromBuffer(data, registry);
  factory ReadReceiptReadersPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ReadReceiptReadersPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ReadReceiptReadersPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ReadReceiptReadersPage.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..pPM<ReadReceiptReader>(3, _omitFieldNames ? '' : 'readers',
        subBuilder: ReadReceiptReader.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'nextCursor')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptReadersPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ReadReceiptReadersPage copyWith(
          void Function(ReadReceiptReadersPage) updates) =>
      super.copyWith((message) => updates(message as ReadReceiptReadersPage))
          as ReadReceiptReadersPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ReadReceiptReadersPage() / ReadReceiptReadersPage.new instead')
  static ReadReceiptReadersPage create() => ReadReceiptReadersPage._();
  static $pb.GeneratedMessage $_createMessage() => ReadReceiptReadersPage._();
  @$core.override
  ReadReceiptReadersPage createEmptyInstance() => ReadReceiptReadersPage._();
  @$core.pragma('dart2js:noInline')
  static ReadReceiptReadersPage getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ReadReceiptReadersPage>(
          ReadReceiptReadersPage.$_createMessage);
  static ReadReceiptReadersPage? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get messageId => $_getN(1);
  @$pb.TagNumber(2)
  set messageId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessageId() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<ReadReceiptReader> get readers => $_getList(2);

  @$pb.TagNumber(4)
  $core.String get nextCursor => $_getSZ(3);
  @$pb.TagNumber(4)
  set nextCursor($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNextCursor() => $_has(3);
  @$pb.TagNumber(4)
  void clearNextCursor() => $_clearField(4);
}

class RelationshipChanged extends $pb.GeneratedMessage {
  factory RelationshipChanged({
    $core.List<$core.int>? targetUserId,
    RelationshipAction? action,
    RelationshipState? resultingState,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = RelationshipChanged._();
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (action != null) result.action = action;
    if (resultingState != null) result.resultingState = resultingState;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  RelationshipChanged._();

  factory RelationshipChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RelationshipChanged()..mergeFromBuffer(data, registry);
  factory RelationshipChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RelationshipChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RelationshipChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RelationshipChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aE<RelationshipAction>(2, _omitFieldNames ? '' : 'action',
        enumValues: RelationshipAction.values)
    ..aE<RelationshipState>(3, _omitFieldNames ? '' : 'resultingState',
        enumValues: RelationshipState.values)
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RelationshipChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RelationshipChanged copyWith(void Function(RelationshipChanged) updates) =>
      super.copyWith((message) => updates(message as RelationshipChanged))
          as RelationshipChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use RelationshipChanged() / RelationshipChanged.new instead')
  static RelationshipChanged create() => RelationshipChanged._();
  static $pb.GeneratedMessage $_createMessage() => RelationshipChanged._();
  @$core.override
  RelationshipChanged createEmptyInstance() => RelationshipChanged._();
  @$core.pragma('dart2js:noInline')
  static RelationshipChanged getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RelationshipChanged>(
          RelationshipChanged.$_createMessage);
  static RelationshipChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get targetUserId => $_getN(0);
  @$pb.TagNumber(1)
  set targetUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  RelationshipAction get action => $_getN(1);
  @$pb.TagNumber(2)
  set action(RelationshipAction value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAction() => $_has(1);
  @$pb.TagNumber(2)
  void clearAction() => $_clearField(2);

  @$pb.TagNumber(3)
  RelationshipState get resultingState => $_getN(2);
  @$pb.TagNumber(3)
  set resultingState(RelationshipState value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasResultingState() => $_has(2);
  @$pb.TagNumber(3)
  void clearResultingState() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

class UserBlockChanged extends $pb.GeneratedMessage {
  factory UserBlockChanged({
    $core.List<$core.int>? targetUserId,
    UserBlockAction? action,
    $core.bool? isBlocked,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = UserBlockChanged._();
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (action != null) result.action = action;
    if (isBlocked != null) result.isBlocked = isBlocked;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  UserBlockChanged._();

  factory UserBlockChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserBlockChanged()..mergeFromBuffer(data, registry);
  factory UserBlockChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UserBlockChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserBlockChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: UserBlockChanged.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aE<UserBlockAction>(2, _omitFieldNames ? '' : 'action',
        enumValues: UserBlockAction.values)
    ..aOB(3, _omitFieldNames ? '' : 'isBlocked')
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserBlockChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserBlockChanged copyWith(void Function(UserBlockChanged) updates) =>
      super.copyWith((message) => updates(message as UserBlockChanged))
          as UserBlockChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UserBlockChanged() / UserBlockChanged.new instead')
  static UserBlockChanged create() => UserBlockChanged._();
  static $pb.GeneratedMessage $_createMessage() => UserBlockChanged._();
  @$core.override
  UserBlockChanged createEmptyInstance() => UserBlockChanged._();
  @$core.pragma('dart2js:noInline')
  static UserBlockChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UserBlockChanged>(
          UserBlockChanged.$_createMessage);
  static UserBlockChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get targetUserId => $_getN(0);
  @$pb.TagNumber(1)
  set targetUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  UserBlockAction get action => $_getN(1);
  @$pb.TagNumber(2)
  set action(UserBlockAction value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAction() => $_has(1);
  @$pb.TagNumber(2)
  void clearAction() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isBlocked => $_getBF(2);
  @$pb.TagNumber(3)
  set isBlocked($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsBlocked() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsBlocked() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

class PersonalRoomHeadPayload extends $pb.GeneratedMessage {
  factory PersonalRoomHeadPayload({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? membershipRevision,
    $core.List<$core.int>? messageId,
    $core.List<$core.int>? senderUserId,
    $core.bool? isMention,
  }) {
    final result = PersonalRoomHeadPayload._();
    if (roomId != null) result.roomId = roomId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (membershipRevision != null)
      result.membershipRevision = membershipRevision;
    if (messageId != null) result.messageId = messageId;
    if (senderUserId != null) result.senderUserId = senderUserId;
    if (isMention != null) result.isMention = isMention;
    return result;
  }

  PersonalRoomHeadPayload._();

  factory PersonalRoomHeadPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalRoomHeadPayload()..mergeFromBuffer(data, registry);
  factory PersonalRoomHeadPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalRoomHeadPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalRoomHeadPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalRoomHeadPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'membershipRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'senderUserId', $pb.PbFieldType.OY)
    ..aOB(6, _omitFieldNames ? '' : 'isMention')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalRoomHeadPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalRoomHeadPayload copyWith(
          void Function(PersonalRoomHeadPayload) updates) =>
      super.copyWith((message) => updates(message as PersonalRoomHeadPayload))
          as PersonalRoomHeadPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalRoomHeadPayload() / PersonalRoomHeadPayload.new instead')
  static PersonalRoomHeadPayload create() => PersonalRoomHeadPayload._();
  static $pb.GeneratedMessage $_createMessage() => PersonalRoomHeadPayload._();
  @$core.override
  PersonalRoomHeadPayload createEmptyInstance() => PersonalRoomHeadPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalRoomHeadPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalRoomHeadPayload>(
          PersonalRoomHeadPayload.$_createMessage);
  static PersonalRoomHeadPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get roomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set roomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get membershipRevision => $_getI64(2);
  @$pb.TagNumber(3)
  set membershipRevision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMembershipRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearMembershipRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get messageId => $_getN(3);
  @$pb.TagNumber(4)
  set messageId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessageId() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessageId() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get senderUserId => $_getN(4);
  @$pb.TagNumber(5)
  set senderUserId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSenderUserId() => $_has(4);
  @$pb.TagNumber(5)
  void clearSenderUserId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get isMention => $_getBF(5);
  @$pb.TagNumber(6)
  set isMention($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasIsMention() => $_has(5);
  @$pb.TagNumber(6)
  void clearIsMention() => $_clearField(6);
}

class PersonalRelationshipPayload extends $pb.GeneratedMessage {
  factory PersonalRelationshipPayload({
    $core.List<$core.int>? targetUserId,
    RelationshipState? state,
    $core.List<$core.int>? requestedByUserId,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalRelationshipPayload._();
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (state != null) result.state = state;
    if (requestedByUserId != null) result.requestedByUserId = requestedByUserId;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalRelationshipPayload._();

  factory PersonalRelationshipPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalRelationshipPayload()..mergeFromBuffer(data, registry);
  factory PersonalRelationshipPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalRelationshipPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalRelationshipPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalRelationshipPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aE<RelationshipState>(2, _omitFieldNames ? '' : 'state',
        enumValues: RelationshipState.values)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'requestedByUserId', $pb.PbFieldType.OY)
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalRelationshipPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalRelationshipPayload copyWith(
          void Function(PersonalRelationshipPayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalRelationshipPayload))
          as PersonalRelationshipPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalRelationshipPayload() / PersonalRelationshipPayload.new instead')
  static PersonalRelationshipPayload create() =>
      PersonalRelationshipPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalRelationshipPayload._();
  @$core.override
  PersonalRelationshipPayload createEmptyInstance() =>
      PersonalRelationshipPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalRelationshipPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalRelationshipPayload>(
          PersonalRelationshipPayload.$_createMessage);
  static PersonalRelationshipPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get targetUserId => $_getN(0);
  @$pb.TagNumber(1)
  set targetUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  RelationshipState get state => $_getN(1);
  @$pb.TagNumber(2)
  set state(RelationshipState value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasState() => $_has(1);
  @$pb.TagNumber(2)
  void clearState() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get requestedByUserId => $_getN(2);
  @$pb.TagNumber(3)
  set requestedByUserId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRequestedByUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearRequestedByUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

class PersonalUserBlockPayload extends $pb.GeneratedMessage {
  factory PersonalUserBlockPayload({
    $core.List<$core.int>? targetUserId,
    $core.String? targetHandle,
    $core.bool? isBlocked,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalUserBlockPayload._();
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (targetHandle != null) result.targetHandle = targetHandle;
    if (isBlocked != null) result.isBlocked = isBlocked;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalUserBlockPayload._();

  factory PersonalUserBlockPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalUserBlockPayload()..mergeFromBuffer(data, registry);
  factory PersonalUserBlockPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalUserBlockPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalUserBlockPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalUserBlockPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'targetHandle')
    ..aOB(3, _omitFieldNames ? '' : 'isBlocked')
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalUserBlockPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalUserBlockPayload copyWith(
          void Function(PersonalUserBlockPayload) updates) =>
      super.copyWith((message) => updates(message as PersonalUserBlockPayload))
          as PersonalUserBlockPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalUserBlockPayload() / PersonalUserBlockPayload.new instead')
  static PersonalUserBlockPayload create() => PersonalUserBlockPayload._();
  static $pb.GeneratedMessage $_createMessage() => PersonalUserBlockPayload._();
  @$core.override
  PersonalUserBlockPayload createEmptyInstance() =>
      PersonalUserBlockPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalUserBlockPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalUserBlockPayload>(
          PersonalUserBlockPayload.$_createMessage);
  static PersonalUserBlockPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get targetUserId => $_getN(0);
  @$pb.TagNumber(1)
  set targetUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get targetHandle => $_getSZ(1);
  @$pb.TagNumber(2)
  set targetHandle($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetHandle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetHandle() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isBlocked => $_getBF(2);
  @$pb.TagNumber(3)
  set isBlocked($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsBlocked() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsBlocked() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

class PersonalStrangerMessagePermissionPayload extends $pb.GeneratedMessage {
  factory PersonalStrangerMessagePermissionPayload({
    $core.bool? allowsStrangerMessages,
    $fixnum.Int64? revision,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalStrangerMessagePermissionPayload._();
    if (allowsStrangerMessages != null)
      result.allowsStrangerMessages = allowsStrangerMessages;
    if (revision != null) result.revision = revision;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalStrangerMessagePermissionPayload._();

  factory PersonalStrangerMessagePermissionPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalStrangerMessagePermissionPayload()
        ..mergeFromBuffer(data, registry);
  factory PersonalStrangerMessagePermissionPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalStrangerMessagePermissionPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalStrangerMessagePermissionPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          PersonalStrangerMessagePermissionPayload.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'allowsStrangerMessages')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalStrangerMessagePermissionPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalStrangerMessagePermissionPayload copyWith(
          void Function(PersonalStrangerMessagePermissionPayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalStrangerMessagePermissionPayload))
          as PersonalStrangerMessagePermissionPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalStrangerMessagePermissionPayload() / PersonalStrangerMessagePermissionPayload.new instead')
  static PersonalStrangerMessagePermissionPayload create() =>
      PersonalStrangerMessagePermissionPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalStrangerMessagePermissionPayload._();
  @$core.override
  PersonalStrangerMessagePermissionPayload createEmptyInstance() =>
      PersonalStrangerMessagePermissionPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalStrangerMessagePermissionPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              PersonalStrangerMessagePermissionPayload>(
          PersonalStrangerMessagePermissionPayload.$_createMessage);
  static PersonalStrangerMessagePermissionPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get allowsStrangerMessages => $_getBF(0);
  @$pb.TagNumber(1)
  set allowsStrangerMessages($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAllowsStrangerMessages() => $_has(0);
  @$pb.TagNumber(1)
  void clearAllowsStrangerMessages() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get revision => $_getI64(1);
  @$pb.TagNumber(2)
  set revision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAtMs() => $_clearField(3);
}

class PersonalUserAddPermissionPayload extends $pb.GeneratedMessage {
  factory PersonalUserAddPermissionPayload({
    $core.bool? allowsBeingAdded,
    $fixnum.Int64? revision,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalUserAddPermissionPayload._();
    if (allowsBeingAdded != null) result.allowsBeingAdded = allowsBeingAdded;
    if (revision != null) result.revision = revision;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalUserAddPermissionPayload._();

  factory PersonalUserAddPermissionPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalUserAddPermissionPayload()..mergeFromBuffer(data, registry);
  factory PersonalUserAddPermissionPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalUserAddPermissionPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalUserAddPermissionPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalUserAddPermissionPayload.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'allowsBeingAdded')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalUserAddPermissionPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalUserAddPermissionPayload copyWith(
          void Function(PersonalUserAddPermissionPayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalUserAddPermissionPayload))
          as PersonalUserAddPermissionPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalUserAddPermissionPayload() / PersonalUserAddPermissionPayload.new instead')
  static PersonalUserAddPermissionPayload create() =>
      PersonalUserAddPermissionPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalUserAddPermissionPayload._();
  @$core.override
  PersonalUserAddPermissionPayload createEmptyInstance() =>
      PersonalUserAddPermissionPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalUserAddPermissionPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalUserAddPermissionPayload>(
          PersonalUserAddPermissionPayload.$_createMessage);
  static PersonalUserAddPermissionPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get allowsBeingAdded => $_getBF(0);
  @$pb.TagNumber(1)
  set allowsBeingAdded($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAllowsBeingAdded() => $_has(0);
  @$pb.TagNumber(1)
  void clearAllowsBeingAdded() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get revision => $_getI64(1);
  @$pb.TagNumber(2)
  set revision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAtMs() => $_clearField(3);
}

class PersonalLiveActivityPreferencesPayload extends $pb.GeneratedMessage {
  factory PersonalLiveActivityPreferencesPayload({
    $core.bool? allowsOnlinePresence,
    $core.bool? allowsTypingIndicators,
    $fixnum.Int64? revision,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalLiveActivityPreferencesPayload._();
    if (allowsOnlinePresence != null)
      result.allowsOnlinePresence = allowsOnlinePresence;
    if (allowsTypingIndicators != null)
      result.allowsTypingIndicators = allowsTypingIndicators;
    if (revision != null) result.revision = revision;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalLiveActivityPreferencesPayload._();

  factory PersonalLiveActivityPreferencesPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalLiveActivityPreferencesPayload()..mergeFromBuffer(data, registry);
  factory PersonalLiveActivityPreferencesPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalLiveActivityPreferencesPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalLiveActivityPreferencesPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          PersonalLiveActivityPreferencesPayload.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'allowsOnlinePresence')
    ..aOB(2, _omitFieldNames ? '' : 'allowsTypingIndicators')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalLiveActivityPreferencesPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalLiveActivityPreferencesPayload copyWith(
          void Function(PersonalLiveActivityPreferencesPayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalLiveActivityPreferencesPayload))
          as PersonalLiveActivityPreferencesPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalLiveActivityPreferencesPayload() / PersonalLiveActivityPreferencesPayload.new instead')
  static PersonalLiveActivityPreferencesPayload create() =>
      PersonalLiveActivityPreferencesPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalLiveActivityPreferencesPayload._();
  @$core.override
  PersonalLiveActivityPreferencesPayload createEmptyInstance() =>
      PersonalLiveActivityPreferencesPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalLiveActivityPreferencesPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              PersonalLiveActivityPreferencesPayload>(
          PersonalLiveActivityPreferencesPayload.$_createMessage);
  static PersonalLiveActivityPreferencesPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get allowsOnlinePresence => $_getBF(0);
  @$pb.TagNumber(1)
  set allowsOnlinePresence($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAllowsOnlinePresence() => $_has(0);
  @$pb.TagNumber(1)
  void clearAllowsOnlinePresence() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allowsTypingIndicators => $_getBF(1);
  @$pb.TagNumber(2)
  set allowsTypingIndicators($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllowsTypingIndicators() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllowsTypingIndicators() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get revision => $_getI64(2);
  @$pb.TagNumber(3)
  set revision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

class PersonalReadReceiptPreferencesPayload extends $pb.GeneratedMessage {
  factory PersonalReadReceiptPreferencesPayload({
    $fixnum.Int64? preferenceRevision,
    $core.bool? allowsDirectReadReceipts,
    $core.bool? allowsGroupReadReceipts,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalReadReceiptPreferencesPayload._();
    if (preferenceRevision != null)
      result.preferenceRevision = preferenceRevision;
    if (allowsDirectReadReceipts != null)
      result.allowsDirectReadReceipts = allowsDirectReadReceipts;
    if (allowsGroupReadReceipts != null)
      result.allowsGroupReadReceipts = allowsGroupReadReceipts;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalReadReceiptPreferencesPayload._();

  factory PersonalReadReceiptPreferencesPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalReadReceiptPreferencesPayload()..mergeFromBuffer(data, registry);
  factory PersonalReadReceiptPreferencesPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalReadReceiptPreferencesPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalReadReceiptPreferencesPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          PersonalReadReceiptPreferencesPayload.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'preferenceRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(2, _omitFieldNames ? '' : 'allowsDirectReadReceipts')
    ..aOB(3, _omitFieldNames ? '' : 'allowsGroupReadReceipts')
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalReadReceiptPreferencesPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalReadReceiptPreferencesPayload copyWith(
          void Function(PersonalReadReceiptPreferencesPayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalReadReceiptPreferencesPayload))
          as PersonalReadReceiptPreferencesPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalReadReceiptPreferencesPayload() / PersonalReadReceiptPreferencesPayload.new instead')
  static PersonalReadReceiptPreferencesPayload create() =>
      PersonalReadReceiptPreferencesPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalReadReceiptPreferencesPayload._();
  @$core.override
  PersonalReadReceiptPreferencesPayload createEmptyInstance() =>
      PersonalReadReceiptPreferencesPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalReadReceiptPreferencesPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              PersonalReadReceiptPreferencesPayload>(
          PersonalReadReceiptPreferencesPayload.$_createMessage);
  static PersonalReadReceiptPreferencesPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get preferenceRevision => $_getI64(0);
  @$pb.TagNumber(1)
  set preferenceRevision($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPreferenceRevision() => $_has(0);
  @$pb.TagNumber(1)
  void clearPreferenceRevision() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allowsDirectReadReceipts => $_getBF(1);
  @$pb.TagNumber(2)
  set allowsDirectReadReceipts($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllowsDirectReadReceipts() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllowsDirectReadReceipts() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get allowsGroupReadReceipts => $_getBF(2);
  @$pb.TagNumber(3)
  set allowsGroupReadReceipts($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAllowsGroupReadReceipts() => $_has(2);
  @$pb.TagNumber(3)
  void clearAllowsGroupReadReceipts() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

/// Server-internal outbox candidate before reciprocal read-receipt policy resolution.
/// Never emitted in wire SyncRecord or SnapshotPage items.
class DirectReadReceiptCandidatePayload extends $pb.GeneratedMessage {
  factory DirectReadReceiptCandidatePayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? readerUserId,
    $fixnum.Int64? readThroughRoomSequence,
    $fixnum.Int64? recordedAtMs,
  }) {
    final result = DirectReadReceiptCandidatePayload._();
    if (roomId != null) result.roomId = roomId;
    if (readerUserId != null) result.readerUserId = readerUserId;
    if (readThroughRoomSequence != null)
      result.readThroughRoomSequence = readThroughRoomSequence;
    if (recordedAtMs != null) result.recordedAtMs = recordedAtMs;
    return result;
  }

  DirectReadReceiptCandidatePayload._();

  factory DirectReadReceiptCandidatePayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DirectReadReceiptCandidatePayload()..mergeFromBuffer(data, registry);
  factory DirectReadReceiptCandidatePayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DirectReadReceiptCandidatePayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DirectReadReceiptCandidatePayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: DirectReadReceiptCandidatePayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'readerUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'readThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'recordedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DirectReadReceiptCandidatePayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DirectReadReceiptCandidatePayload copyWith(
          void Function(DirectReadReceiptCandidatePayload) updates) =>
      super.copyWith((message) =>
              updates(message as DirectReadReceiptCandidatePayload))
          as DirectReadReceiptCandidatePayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DirectReadReceiptCandidatePayload() / DirectReadReceiptCandidatePayload.new instead')
  static DirectReadReceiptCandidatePayload create() =>
      DirectReadReceiptCandidatePayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      DirectReadReceiptCandidatePayload._();
  @$core.override
  DirectReadReceiptCandidatePayload createEmptyInstance() =>
      DirectReadReceiptCandidatePayload._();
  @$core.pragma('dart2js:noInline')
  static DirectReadReceiptCandidatePayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DirectReadReceiptCandidatePayload>(
          DirectReadReceiptCandidatePayload.$_createMessage);
  static DirectReadReceiptCandidatePayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get readerUserId => $_getN(1);
  @$pb.TagNumber(2)
  set readerUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReaderUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearReaderUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get readThroughRoomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set readThroughRoomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasReadThroughRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearReadThroughRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get recordedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set recordedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRecordedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearRecordedAtMs() => $_clearField(4);
}

class PersonalDirectReadReceiptPayload extends $pb.GeneratedMessage {
  factory PersonalDirectReadReceiptPayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? readerUserId,
    $fixnum.Int64? readThroughRoomSequence,
    $fixnum.Int64? recordedAtMs,
    $core.bool? isVisible,
    $fixnum.Int64? readerPreferenceRevision,
    $fixnum.Int64? viewerPreferenceRevision,
  }) {
    final result = PersonalDirectReadReceiptPayload._();
    if (roomId != null) result.roomId = roomId;
    if (readerUserId != null) result.readerUserId = readerUserId;
    if (readThroughRoomSequence != null)
      result.readThroughRoomSequence = readThroughRoomSequence;
    if (recordedAtMs != null) result.recordedAtMs = recordedAtMs;
    if (isVisible != null) result.isVisible = isVisible;
    if (readerPreferenceRevision != null)
      result.readerPreferenceRevision = readerPreferenceRevision;
    if (viewerPreferenceRevision != null)
      result.viewerPreferenceRevision = viewerPreferenceRevision;
    return result;
  }

  PersonalDirectReadReceiptPayload._();

  factory PersonalDirectReadReceiptPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalDirectReadReceiptPayload()..mergeFromBuffer(data, registry);
  factory PersonalDirectReadReceiptPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalDirectReadReceiptPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalDirectReadReceiptPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalDirectReadReceiptPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'readerUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'readThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'recordedAtMs')
    ..aOB(5, _omitFieldNames ? '' : 'isVisible')
    ..a<$fixnum.Int64>(6, _omitFieldNames ? '' : 'readerPreferenceRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(7, _omitFieldNames ? '' : 'viewerPreferenceRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalDirectReadReceiptPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalDirectReadReceiptPayload copyWith(
          void Function(PersonalDirectReadReceiptPayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalDirectReadReceiptPayload))
          as PersonalDirectReadReceiptPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalDirectReadReceiptPayload() / PersonalDirectReadReceiptPayload.new instead')
  static PersonalDirectReadReceiptPayload create() =>
      PersonalDirectReadReceiptPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalDirectReadReceiptPayload._();
  @$core.override
  PersonalDirectReadReceiptPayload createEmptyInstance() =>
      PersonalDirectReadReceiptPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalDirectReadReceiptPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalDirectReadReceiptPayload>(
          PersonalDirectReadReceiptPayload.$_createMessage);
  static PersonalDirectReadReceiptPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get readerUserId => $_getN(1);
  @$pb.TagNumber(2)
  set readerUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReaderUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearReaderUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get readThroughRoomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set readThroughRoomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasReadThroughRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearReadThroughRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get recordedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set recordedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRecordedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearRecordedAtMs() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get isVisible => $_getBF(4);
  @$pb.TagNumber(5)
  set isVisible($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasIsVisible() => $_has(4);
  @$pb.TagNumber(5)
  void clearIsVisible() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get readerPreferenceRevision => $_getI64(5);
  @$pb.TagNumber(6)
  set readerPreferenceRevision($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasReaderPreferenceRevision() => $_has(5);
  @$pb.TagNumber(6)
  void clearReaderPreferenceRevision() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get viewerPreferenceRevision => $_getI64(6);
  @$pb.TagNumber(7)
  set viewerPreferenceRevision($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasViewerPreferenceRevision() => $_has(6);
  @$pb.TagNumber(7)
  void clearViewerPreferenceRevision() => $_clearField(7);
}

class PersonalOwnReadWatermarkPayload extends $pb.GeneratedMessage {
  factory PersonalOwnReadWatermarkPayload({
    $core.List<$core.int>? roomId,
    $fixnum.Int64? readThroughRoomSequence,
    $fixnum.Int64? recordedAtMs,
  }) {
    final result = PersonalOwnReadWatermarkPayload._();
    if (roomId != null) result.roomId = roomId;
    if (readThroughRoomSequence != null)
      result.readThroughRoomSequence = readThroughRoomSequence;
    if (recordedAtMs != null) result.recordedAtMs = recordedAtMs;
    return result;
  }

  PersonalOwnReadWatermarkPayload._();

  factory PersonalOwnReadWatermarkPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalOwnReadWatermarkPayload()..mergeFromBuffer(data, registry);
  factory PersonalOwnReadWatermarkPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalOwnReadWatermarkPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalOwnReadWatermarkPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalOwnReadWatermarkPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'readThroughRoomSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(3, _omitFieldNames ? '' : 'recordedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalOwnReadWatermarkPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalOwnReadWatermarkPayload copyWith(
          void Function(PersonalOwnReadWatermarkPayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalOwnReadWatermarkPayload))
          as PersonalOwnReadWatermarkPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalOwnReadWatermarkPayload() / PersonalOwnReadWatermarkPayload.new instead')
  static PersonalOwnReadWatermarkPayload create() =>
      PersonalOwnReadWatermarkPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalOwnReadWatermarkPayload._();
  @$core.override
  PersonalOwnReadWatermarkPayload createEmptyInstance() =>
      PersonalOwnReadWatermarkPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalOwnReadWatermarkPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalOwnReadWatermarkPayload>(
          PersonalOwnReadWatermarkPayload.$_createMessage);
  static PersonalOwnReadWatermarkPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get readThroughRoomSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set readThroughRoomSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReadThroughRoomSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearReadThroughRoomSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get recordedAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set recordedAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRecordedAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearRecordedAtMs() => $_clearField(3);
}

class PersonalConversationStatePayload extends $pb.GeneratedMessage {
  factory PersonalConversationStatePayload({
    $core.List<$core.int>? roomId,
    $core.bool? isPinned,
    $core.bool? isArchived,
    $fixnum.Int64? muteUntilMs,
    $fixnum.Int64? revision,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalConversationStatePayload._();
    if (roomId != null) result.roomId = roomId;
    if (isPinned != null) result.isPinned = isPinned;
    if (isArchived != null) result.isArchived = isArchived;
    if (muteUntilMs != null) result.muteUntilMs = muteUntilMs;
    if (revision != null) result.revision = revision;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalConversationStatePayload._();

  factory PersonalConversationStatePayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalConversationStatePayload()..mergeFromBuffer(data, registry);
  factory PersonalConversationStatePayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalConversationStatePayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalConversationStatePayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalConversationStatePayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'isPinned')
    ..aOB(3, _omitFieldNames ? '' : 'isArchived')
    ..aInt64(4, _omitFieldNames ? '' : 'muteUntilMs')
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(6, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalConversationStatePayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalConversationStatePayload copyWith(
          void Function(PersonalConversationStatePayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalConversationStatePayload))
          as PersonalConversationStatePayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalConversationStatePayload() / PersonalConversationStatePayload.new instead')
  static PersonalConversationStatePayload create() =>
      PersonalConversationStatePayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalConversationStatePayload._();
  @$core.override
  PersonalConversationStatePayload createEmptyInstance() =>
      PersonalConversationStatePayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalConversationStatePayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalConversationStatePayload>(
          PersonalConversationStatePayload.$_createMessage);
  static PersonalConversationStatePayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isPinned => $_getBF(1);
  @$pb.TagNumber(2)
  set isPinned($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsPinned() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsPinned() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get isArchived => $_getBF(2);
  @$pb.TagNumber(3)
  set isArchived($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIsArchived() => $_has(2);
  @$pb.TagNumber(3)
  void clearIsArchived() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get muteUntilMs => $_getI64(3);
  @$pb.TagNumber(4)
  set muteUntilMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMuteUntilMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearMuteUntilMs() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get revision => $_getI64(4);
  @$pb.TagNumber(5)
  set revision($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRevision() => $_has(4);
  @$pb.TagNumber(5)
  void clearRevision() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get updatedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasUpdatedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearUpdatedAtMs() => $_clearField(6);
}

class FavoriteAttachmentPayload extends $pb.GeneratedMessage {
  factory FavoriteAttachmentPayload({
    $core.List<$core.int>? mediaId,
    $core.String? name,
    $core.String? contentType,
    $fixnum.Int64? byteCount,
  }) {
    final result = FavoriteAttachmentPayload._();
    if (mediaId != null) result.mediaId = mediaId;
    if (name != null) result.name = name;
    if (contentType != null) result.contentType = contentType;
    if (byteCount != null) result.byteCount = byteCount;
    return result;
  }

  FavoriteAttachmentPayload._();

  factory FavoriteAttachmentPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FavoriteAttachmentPayload()..mergeFromBuffer(data, registry);
  factory FavoriteAttachmentPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FavoriteAttachmentPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FavoriteAttachmentPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: FavoriteAttachmentPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'mediaId', $pb.PbFieldType.OY)
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'contentType')
    ..aInt64(4, _omitFieldNames ? '' : 'byteCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FavoriteAttachmentPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FavoriteAttachmentPayload copyWith(
          void Function(FavoriteAttachmentPayload) updates) =>
      super.copyWith((message) => updates(message as FavoriteAttachmentPayload))
          as FavoriteAttachmentPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use FavoriteAttachmentPayload() / FavoriteAttachmentPayload.new instead')
  static FavoriteAttachmentPayload create() => FavoriteAttachmentPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      FavoriteAttachmentPayload._();
  @$core.override
  FavoriteAttachmentPayload createEmptyInstance() =>
      FavoriteAttachmentPayload._();
  @$core.pragma('dart2js:noInline')
  static FavoriteAttachmentPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<FavoriteAttachmentPayload>(
          FavoriteAttachmentPayload.$_createMessage);
  static FavoriteAttachmentPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get mediaId => $_getN(0);
  @$pb.TagNumber(1)
  set mediaId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMediaId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMediaId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get contentType => $_getSZ(2);
  @$pb.TagNumber(3)
  set contentType($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasContentType() => $_has(2);
  @$pb.TagNumber(3)
  void clearContentType() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get byteCount => $_getI64(3);
  @$pb.TagNumber(4)
  set byteCount($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByteCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearByteCount() => $_clearField(4);
}

class FavoriteSnapshotPayload extends $pb.GeneratedMessage {
  factory FavoriteSnapshotPayload({
    $core.List<$core.int>? id,
    $core.List<$core.int>? sourceRoomId,
    $core.List<$core.int>? sourceMessageId,
    $fixnum.Int64? sourceRevision,
    $core.String? senderName,
    $core.String? sourceName,
    $core.String? text,
    $core.Iterable<MessageEntity>? entities,
    $core.Iterable<FavoriteAttachmentPayload>? attachments,
    $core.Iterable<MessageSendMention>? mentions,
    $core.String? replyPreview,
    $fixnum.Int64? messageTimeMs,
    $fixnum.Int64? savedAtMs,
  }) {
    final result = FavoriteSnapshotPayload._();
    if (id != null) result.id = id;
    if (sourceRoomId != null) result.sourceRoomId = sourceRoomId;
    if (sourceMessageId != null) result.sourceMessageId = sourceMessageId;
    if (sourceRevision != null) result.sourceRevision = sourceRevision;
    if (senderName != null) result.senderName = senderName;
    if (sourceName != null) result.sourceName = sourceName;
    if (text != null) result.text = text;
    if (entities != null) result.entities.addAll(entities);
    if (attachments != null) result.attachments.addAll(attachments);
    if (mentions != null) result.mentions.addAll(mentions);
    if (replyPreview != null) result.replyPreview = replyPreview;
    if (messageTimeMs != null) result.messageTimeMs = messageTimeMs;
    if (savedAtMs != null) result.savedAtMs = savedAtMs;
    return result;
  }

  FavoriteSnapshotPayload._();

  factory FavoriteSnapshotPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FavoriteSnapshotPayload()..mergeFromBuffer(data, registry);
  factory FavoriteSnapshotPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      FavoriteSnapshotPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'FavoriteSnapshotPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: FavoriteSnapshotPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'id', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'sourceRoomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'sourceMessageId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'sourceRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(5, _omitFieldNames ? '' : 'senderName')
    ..aOS(6, _omitFieldNames ? '' : 'sourceName')
    ..aOS(7, _omitFieldNames ? '' : 'text')
    ..pPM<MessageEntity>(8, _omitFieldNames ? '' : 'entities',
        subBuilder: MessageEntity.$_createMessage)
    ..pPM<FavoriteAttachmentPayload>(9, _omitFieldNames ? '' : 'attachments',
        subBuilder: FavoriteAttachmentPayload.$_createMessage)
    ..pPM<MessageSendMention>(10, _omitFieldNames ? '' : 'mentions',
        subBuilder: MessageSendMention.$_createMessage)
    ..aOS(11, _omitFieldNames ? '' : 'replyPreview')
    ..aInt64(12, _omitFieldNames ? '' : 'messageTimeMs')
    ..aInt64(13, _omitFieldNames ? '' : 'savedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FavoriteSnapshotPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  FavoriteSnapshotPayload copyWith(
          void Function(FavoriteSnapshotPayload) updates) =>
      super.copyWith((message) => updates(message as FavoriteSnapshotPayload))
          as FavoriteSnapshotPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use FavoriteSnapshotPayload() / FavoriteSnapshotPayload.new instead')
  static FavoriteSnapshotPayload create() => FavoriteSnapshotPayload._();
  static $pb.GeneratedMessage $_createMessage() => FavoriteSnapshotPayload._();
  @$core.override
  FavoriteSnapshotPayload createEmptyInstance() => FavoriteSnapshotPayload._();
  @$core.pragma('dart2js:noInline')
  static FavoriteSnapshotPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<FavoriteSnapshotPayload>(
          FavoriteSnapshotPayload.$_createMessage);
  static FavoriteSnapshotPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get id => $_getN(0);
  @$pb.TagNumber(1)
  set id($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get sourceRoomId => $_getN(1);
  @$pb.TagNumber(2)
  set sourceRoomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSourceRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSourceRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get sourceMessageId => $_getN(2);
  @$pb.TagNumber(3)
  set sourceMessageId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSourceMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearSourceMessageId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get sourceRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set sourceRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSourceRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearSourceRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get senderName => $_getSZ(4);
  @$pb.TagNumber(5)
  set senderName($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSenderName() => $_has(4);
  @$pb.TagNumber(5)
  void clearSenderName() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get sourceName => $_getSZ(5);
  @$pb.TagNumber(6)
  set sourceName($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSourceName() => $_has(5);
  @$pb.TagNumber(6)
  void clearSourceName() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get text => $_getSZ(6);
  @$pb.TagNumber(7)
  set text($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasText() => $_has(6);
  @$pb.TagNumber(7)
  void clearText() => $_clearField(7);

  @$pb.TagNumber(8)
  $pb.PbList<MessageEntity> get entities => $_getList(7);

  @$pb.TagNumber(9)
  $pb.PbList<FavoriteAttachmentPayload> get attachments => $_getList(8);

  @$pb.TagNumber(10)
  $pb.PbList<MessageSendMention> get mentions => $_getList(9);

  @$pb.TagNumber(11)
  $core.String get replyPreview => $_getSZ(10);
  @$pb.TagNumber(11)
  set replyPreview($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasReplyPreview() => $_has(10);
  @$pb.TagNumber(11)
  void clearReplyPreview() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get messageTimeMs => $_getI64(11);
  @$pb.TagNumber(12)
  set messageTimeMs($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasMessageTimeMs() => $_has(11);
  @$pb.TagNumber(12)
  void clearMessageTimeMs() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get savedAtMs => $_getI64(12);
  @$pb.TagNumber(13)
  set savedAtMs($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasSavedAtMs() => $_has(12);
  @$pb.TagNumber(13)
  void clearSavedAtMs() => $_clearField(13);
}

class PersonalFavoriteSnapshotChangePayload extends $pb.GeneratedMessage {
  factory PersonalFavoriteSnapshotChangePayload({
    $core.List<$core.int>? id,
    FavoriteSnapshotPayload? snapshot,
  }) {
    final result = PersonalFavoriteSnapshotChangePayload._();
    if (id != null) result.id = id;
    if (snapshot != null) result.snapshot = snapshot;
    return result;
  }

  PersonalFavoriteSnapshotChangePayload._();

  factory PersonalFavoriteSnapshotChangePayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalFavoriteSnapshotChangePayload()..mergeFromBuffer(data, registry);
  factory PersonalFavoriteSnapshotChangePayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalFavoriteSnapshotChangePayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalFavoriteSnapshotChangePayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          PersonalFavoriteSnapshotChangePayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'id', $pb.PbFieldType.OY)
    ..aOM<FavoriteSnapshotPayload>(2, _omitFieldNames ? '' : 'snapshot',
        subBuilder: FavoriteSnapshotPayload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalFavoriteSnapshotChangePayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalFavoriteSnapshotChangePayload copyWith(
          void Function(PersonalFavoriteSnapshotChangePayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalFavoriteSnapshotChangePayload))
          as PersonalFavoriteSnapshotChangePayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalFavoriteSnapshotChangePayload() / PersonalFavoriteSnapshotChangePayload.new instead')
  static PersonalFavoriteSnapshotChangePayload create() =>
      PersonalFavoriteSnapshotChangePayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalFavoriteSnapshotChangePayload._();
  @$core.override
  PersonalFavoriteSnapshotChangePayload createEmptyInstance() =>
      PersonalFavoriteSnapshotChangePayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalFavoriteSnapshotChangePayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              PersonalFavoriteSnapshotChangePayload>(
          PersonalFavoriteSnapshotChangePayload.$_createMessage);
  static PersonalFavoriteSnapshotChangePayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get id => $_getN(0);
  @$pb.TagNumber(1)
  set id($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  FavoriteSnapshotPayload get snapshot => $_getN(1);
  @$pb.TagNumber(2)
  set snapshot(FavoriteSnapshotPayload value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSnapshot() => $_has(1);
  @$pb.TagNumber(2)
  void clearSnapshot() => $_clearField(2);
  @$pb.TagNumber(2)
  FavoriteSnapshotPayload ensureSnapshot() => $_ensure(1);
}

class PersonalContactAliasInvalidationPayload extends $pb.GeneratedMessage {
  factory PersonalContactAliasInvalidationPayload({
    $core.List<$core.int>? targetUserId,
    $fixnum.Int64? revision,
  }) {
    final result = PersonalContactAliasInvalidationPayload._();
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (revision != null) result.revision = revision;
    return result;
  }

  PersonalContactAliasInvalidationPayload._();

  factory PersonalContactAliasInvalidationPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalContactAliasInvalidationPayload()
        ..mergeFromBuffer(data, registry);
  factory PersonalContactAliasInvalidationPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalContactAliasInvalidationPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalContactAliasInvalidationPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          PersonalContactAliasInvalidationPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalContactAliasInvalidationPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalContactAliasInvalidationPayload copyWith(
          void Function(PersonalContactAliasInvalidationPayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalContactAliasInvalidationPayload))
          as PersonalContactAliasInvalidationPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalContactAliasInvalidationPayload() / PersonalContactAliasInvalidationPayload.new instead')
  static PersonalContactAliasInvalidationPayload create() =>
      PersonalContactAliasInvalidationPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalContactAliasInvalidationPayload._();
  @$core.override
  PersonalContactAliasInvalidationPayload createEmptyInstance() =>
      PersonalContactAliasInvalidationPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalContactAliasInvalidationPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              PersonalContactAliasInvalidationPayload>(
          PersonalContactAliasInvalidationPayload.$_createMessage);
  static PersonalContactAliasInvalidationPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get targetUserId => $_getN(0);
  @$pb.TagNumber(1)
  set targetUserId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get revision => $_getI64(1);
  @$pb.TagNumber(2)
  set revision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearRevision() => $_clearField(2);
}

class PersonalDirectRoomProfilePayload extends $pb.GeneratedMessage {
  factory PersonalDirectRoomProfilePayload({
    $core.List<$core.int>? roomId,
    $core.List<$core.int>? targetUserId,
    $core.String? publicHandle,
    $core.String? displayName,
    AccountDisplayKind? accountKind,
    $fixnum.Int64? revision,
    $fixnum.Int64? roomCreatedAtMs,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalDirectRoomProfilePayload._();
    if (roomId != null) result.roomId = roomId;
    if (targetUserId != null) result.targetUserId = targetUserId;
    if (publicHandle != null) result.publicHandle = publicHandle;
    if (displayName != null) result.displayName = displayName;
    if (accountKind != null) result.accountKind = accountKind;
    if (revision != null) result.revision = revision;
    if (roomCreatedAtMs != null) result.roomCreatedAtMs = roomCreatedAtMs;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalDirectRoomProfilePayload._();

  factory PersonalDirectRoomProfilePayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalDirectRoomProfilePayload()..mergeFromBuffer(data, registry);
  factory PersonalDirectRoomProfilePayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalDirectRoomProfilePayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalDirectRoomProfilePayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalDirectRoomProfilePayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'targetUserId', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'publicHandle')
    ..aOS(4, _omitFieldNames ? '' : 'displayName')
    ..aE<AccountDisplayKind>(5, _omitFieldNames ? '' : 'accountKind',
        enumValues: AccountDisplayKind.values)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(7, _omitFieldNames ? '' : 'roomCreatedAtMs')
    ..aInt64(8, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalDirectRoomProfilePayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalDirectRoomProfilePayload copyWith(
          void Function(PersonalDirectRoomProfilePayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalDirectRoomProfilePayload))
          as PersonalDirectRoomProfilePayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalDirectRoomProfilePayload() / PersonalDirectRoomProfilePayload.new instead')
  static PersonalDirectRoomProfilePayload create() =>
      PersonalDirectRoomProfilePayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalDirectRoomProfilePayload._();
  @$core.override
  PersonalDirectRoomProfilePayload createEmptyInstance() =>
      PersonalDirectRoomProfilePayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalDirectRoomProfilePayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalDirectRoomProfilePayload>(
          PersonalDirectRoomProfilePayload.$_createMessage);
  static PersonalDirectRoomProfilePayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get targetUserId => $_getN(1);
  @$pb.TagNumber(2)
  set targetUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get publicHandle => $_getSZ(2);
  @$pb.TagNumber(3)
  set publicHandle($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPublicHandle() => $_has(2);
  @$pb.TagNumber(3)
  void clearPublicHandle() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get displayName => $_getSZ(3);
  @$pb.TagNumber(4)
  set displayName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDisplayName() => $_has(3);
  @$pb.TagNumber(4)
  void clearDisplayName() => $_clearField(4);

  @$pb.TagNumber(5)
  AccountDisplayKind get accountKind => $_getN(4);
  @$pb.TagNumber(5)
  set accountKind(AccountDisplayKind value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasAccountKind() => $_has(4);
  @$pb.TagNumber(5)
  void clearAccountKind() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get revision => $_getI64(5);
  @$pb.TagNumber(6)
  set revision($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRevision() => $_has(5);
  @$pb.TagNumber(6)
  void clearRevision() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get roomCreatedAtMs => $_getI64(6);
  @$pb.TagNumber(7)
  set roomCreatedAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasRoomCreatedAtMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearRoomCreatedAtMs() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get updatedAtMs => $_getI64(7);
  @$pb.TagNumber(8)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasUpdatedAtMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearUpdatedAtMs() => $_clearField(8);
}

class PersonalTimelineActivityPayload extends $pb.GeneratedMessage {
  factory PersonalTimelineActivityPayload({
    TimelineActivityKind? kind,
    $core.List<$core.int>? roomId,
    $fixnum.Int64? timelineSequence,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = PersonalTimelineActivityPayload._();
    if (kind != null) result.kind = kind;
    if (roomId != null) result.roomId = roomId;
    if (timelineSequence != null) result.timelineSequence = timelineSequence;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  PersonalTimelineActivityPayload._();

  factory PersonalTimelineActivityPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalTimelineActivityPayload()..mergeFromBuffer(data, registry);
  factory PersonalTimelineActivityPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalTimelineActivityPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalTimelineActivityPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalTimelineActivityPayload.$_createMessage)
    ..aE<TimelineActivityKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: TimelineActivityKind.values)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'timelineSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalTimelineActivityPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalTimelineActivityPayload copyWith(
          void Function(PersonalTimelineActivityPayload) updates) =>
      super.copyWith(
              (message) => updates(message as PersonalTimelineActivityPayload))
          as PersonalTimelineActivityPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalTimelineActivityPayload() / PersonalTimelineActivityPayload.new instead')
  static PersonalTimelineActivityPayload create() =>
      PersonalTimelineActivityPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalTimelineActivityPayload._();
  @$core.override
  PersonalTimelineActivityPayload createEmptyInstance() =>
      PersonalTimelineActivityPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalTimelineActivityPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalTimelineActivityPayload>(
          PersonalTimelineActivityPayload.$_createMessage);
  static PersonalTimelineActivityPayload? _defaultInstance;

  @$pb.TagNumber(1)
  TimelineActivityKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(TimelineActivityKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get timelineSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set timelineSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTimelineSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearTimelineSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasServerCreatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearServerCreatedAtMs() => $_clearField(4);
}

class PersonalDirectSendingCapabilityPayload extends $pb.GeneratedMessage {
  factory PersonalDirectSendingCapabilityPayload({
    $core.List<$core.int>? roomId,
    $core.bool? canSend,
    $fixnum.Int64? stateVersion,
    $fixnum.Int64? updatedAtMs,
  }) {
    final result = PersonalDirectSendingCapabilityPayload._();
    if (roomId != null) result.roomId = roomId;
    if (canSend != null) result.canSend = canSend;
    if (stateVersion != null) result.stateVersion = stateVersion;
    if (updatedAtMs != null) result.updatedAtMs = updatedAtMs;
    return result;
  }

  PersonalDirectSendingCapabilityPayload._();

  factory PersonalDirectSendingCapabilityPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalDirectSendingCapabilityPayload()..mergeFromBuffer(data, registry);
  factory PersonalDirectSendingCapabilityPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalDirectSendingCapabilityPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalDirectSendingCapabilityPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance:
          PersonalDirectSendingCapabilityPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'canSend')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'stateVersion', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalDirectSendingCapabilityPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalDirectSendingCapabilityPayload copyWith(
          void Function(PersonalDirectSendingCapabilityPayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalDirectSendingCapabilityPayload))
          as PersonalDirectSendingCapabilityPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalDirectSendingCapabilityPayload() / PersonalDirectSendingCapabilityPayload.new instead')
  static PersonalDirectSendingCapabilityPayload create() =>
      PersonalDirectSendingCapabilityPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalDirectSendingCapabilityPayload._();
  @$core.override
  PersonalDirectSendingCapabilityPayload createEmptyInstance() =>
      PersonalDirectSendingCapabilityPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalDirectSendingCapabilityPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
              PersonalDirectSendingCapabilityPayload>(
          PersonalDirectSendingCapabilityPayload.$_createMessage);
  static PersonalDirectSendingCapabilityPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get canSend => $_getBF(1);
  @$pb.TagNumber(2)
  set canSend($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCanSend() => $_has(1);
  @$pb.TagNumber(2)
  void clearCanSend() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get stateVersion => $_getI64(2);
  @$pb.TagNumber(3)
  set stateVersion($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasStateVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearStateVersion() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAtMs() => $_clearField(4);
}

class PersonalProfileInvalidationPayload extends $pb.GeneratedMessage {
  factory PersonalProfileInvalidationPayload({
    $core.List<$core.int>? userId,
    $fixnum.Int64? minimumProfileRevision,
    ProfileVisibilityState? profileState,
  }) {
    final result = PersonalProfileInvalidationPayload._();
    if (userId != null) result.userId = userId;
    if (minimumProfileRevision != null)
      result.minimumProfileRevision = minimumProfileRevision;
    if (profileState != null) result.profileState = profileState;
    return result;
  }

  PersonalProfileInvalidationPayload._();

  factory PersonalProfileInvalidationPayload.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalProfileInvalidationPayload()..mergeFromBuffer(data, registry);
  factory PersonalProfileInvalidationPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalProfileInvalidationPayload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalProfileInvalidationPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalProfileInvalidationPayload.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'minimumProfileRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aE<ProfileVisibilityState>(3, _omitFieldNames ? '' : 'profileState',
        enumValues: ProfileVisibilityState.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalProfileInvalidationPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalProfileInvalidationPayload copyWith(
          void Function(PersonalProfileInvalidationPayload) updates) =>
      super.copyWith((message) =>
              updates(message as PersonalProfileInvalidationPayload))
          as PersonalProfileInvalidationPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PersonalProfileInvalidationPayload() / PersonalProfileInvalidationPayload.new instead')
  static PersonalProfileInvalidationPayload create() =>
      PersonalProfileInvalidationPayload._();
  static $pb.GeneratedMessage $_createMessage() =>
      PersonalProfileInvalidationPayload._();
  @$core.override
  PersonalProfileInvalidationPayload createEmptyInstance() =>
      PersonalProfileInvalidationPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalProfileInvalidationPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalProfileInvalidationPayload>(
          PersonalProfileInvalidationPayload.$_createMessage);
  static PersonalProfileInvalidationPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get minimumProfileRevision => $_getI64(1);
  @$pb.TagNumber(2)
  set minimumProfileRevision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMinimumProfileRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearMinimumProfileRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  ProfileVisibilityState get profileState => $_getN(2);
  @$pb.TagNumber(3)
  set profileState(ProfileVisibilityState value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasProfileState() => $_has(2);
  @$pb.TagNumber(3)
  void clearProfileState() => $_clearField(3);
}

enum PersonalSyncPayload_Kind {
  groupCreated,
  membershipChanged,
  ownershipTransferred,
  groupDissolved,
  roomHead,
  relationship,
  userBlock,
  strangerMessagePermission,
  userAddPermission,
  liveActivityPreferences,
  readReceiptPreferences,
  directReadReceipt,
  ownReadWatermark,
  conversationState,
  favoriteSnapshot,
  contactAlias,
  directRoomProfile,
  timelineActivity,
  directSendingCapability,
  profileInvalidation,
  directReadReceiptCandidate,
  notSet
}

class PersonalSyncPayload extends $pb.GeneratedMessage {
  factory PersonalSyncPayload({
    GroupCreatedPayload? groupCreated,
    GroupMembershipChangedPayload? membershipChanged,
    GroupOwnershipTransferredPayload? ownershipTransferred,
    GroupDissolvedPayload? groupDissolved,
    PersonalRoomHeadPayload? roomHead,
    PersonalRelationshipPayload? relationship,
    PersonalUserBlockPayload? userBlock,
    PersonalStrangerMessagePermissionPayload? strangerMessagePermission,
    PersonalUserAddPermissionPayload? userAddPermission,
    PersonalLiveActivityPreferencesPayload? liveActivityPreferences,
    PersonalReadReceiptPreferencesPayload? readReceiptPreferences,
    PersonalDirectReadReceiptPayload? directReadReceipt,
    PersonalOwnReadWatermarkPayload? ownReadWatermark,
    PersonalConversationStatePayload? conversationState,
    PersonalFavoriteSnapshotChangePayload? favoriteSnapshot,
    PersonalContactAliasInvalidationPayload? contactAlias,
    PersonalDirectRoomProfilePayload? directRoomProfile,
    PersonalTimelineActivityPayload? timelineActivity,
    PersonalDirectSendingCapabilityPayload? directSendingCapability,
    PersonalProfileInvalidationPayload? profileInvalidation,
    DirectReadReceiptCandidatePayload? directReadReceiptCandidate,
  }) {
    final result = PersonalSyncPayload._();
    if (groupCreated != null) result.groupCreated = groupCreated;
    if (membershipChanged != null) result.membershipChanged = membershipChanged;
    if (ownershipTransferred != null)
      result.ownershipTransferred = ownershipTransferred;
    if (groupDissolved != null) result.groupDissolved = groupDissolved;
    if (roomHead != null) result.roomHead = roomHead;
    if (relationship != null) result.relationship = relationship;
    if (userBlock != null) result.userBlock = userBlock;
    if (strangerMessagePermission != null)
      result.strangerMessagePermission = strangerMessagePermission;
    if (userAddPermission != null) result.userAddPermission = userAddPermission;
    if (liveActivityPreferences != null)
      result.liveActivityPreferences = liveActivityPreferences;
    if (readReceiptPreferences != null)
      result.readReceiptPreferences = readReceiptPreferences;
    if (directReadReceipt != null) result.directReadReceipt = directReadReceipt;
    if (ownReadWatermark != null) result.ownReadWatermark = ownReadWatermark;
    if (conversationState != null) result.conversationState = conversationState;
    if (favoriteSnapshot != null) result.favoriteSnapshot = favoriteSnapshot;
    if (contactAlias != null) result.contactAlias = contactAlias;
    if (directRoomProfile != null) result.directRoomProfile = directRoomProfile;
    if (timelineActivity != null) result.timelineActivity = timelineActivity;
    if (directSendingCapability != null)
      result.directSendingCapability = directSendingCapability;
    if (profileInvalidation != null)
      result.profileInvalidation = profileInvalidation;
    if (directReadReceiptCandidate != null)
      result.directReadReceiptCandidate = directReadReceiptCandidate;
    return result;
  }

  PersonalSyncPayload._();

  factory PersonalSyncPayload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalSyncPayload()..mergeFromBuffer(data, registry);
  factory PersonalSyncPayload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PersonalSyncPayload()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, PersonalSyncPayload_Kind>
      _PersonalSyncPayload_KindByTag = {
    1: PersonalSyncPayload_Kind.groupCreated,
    2: PersonalSyncPayload_Kind.membershipChanged,
    3: PersonalSyncPayload_Kind.ownershipTransferred,
    4: PersonalSyncPayload_Kind.groupDissolved,
    5: PersonalSyncPayload_Kind.roomHead,
    6: PersonalSyncPayload_Kind.relationship,
    7: PersonalSyncPayload_Kind.userBlock,
    8: PersonalSyncPayload_Kind.strangerMessagePermission,
    9: PersonalSyncPayload_Kind.userAddPermission,
    10: PersonalSyncPayload_Kind.liveActivityPreferences,
    11: PersonalSyncPayload_Kind.readReceiptPreferences,
    12: PersonalSyncPayload_Kind.directReadReceipt,
    13: PersonalSyncPayload_Kind.ownReadWatermark,
    14: PersonalSyncPayload_Kind.conversationState,
    15: PersonalSyncPayload_Kind.favoriteSnapshot,
    16: PersonalSyncPayload_Kind.contactAlias,
    17: PersonalSyncPayload_Kind.directRoomProfile,
    18: PersonalSyncPayload_Kind.timelineActivity,
    19: PersonalSyncPayload_Kind.directSendingCapability,
    20: PersonalSyncPayload_Kind.profileInvalidation,
    21: PersonalSyncPayload_Kind.directReadReceiptCandidate,
    0: PersonalSyncPayload_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PersonalSyncPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PersonalSyncPayload.$_createMessage)
    ..oo(0, [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21
    ])
    ..aOM<GroupCreatedPayload>(1, _omitFieldNames ? '' : 'groupCreated',
        subBuilder: GroupCreatedPayload.$_createMessage)
    ..aOM<GroupMembershipChangedPayload>(
        2, _omitFieldNames ? '' : 'membershipChanged',
        subBuilder: GroupMembershipChangedPayload.$_createMessage)
    ..aOM<GroupOwnershipTransferredPayload>(
        3, _omitFieldNames ? '' : 'ownershipTransferred',
        subBuilder: GroupOwnershipTransferredPayload.$_createMessage)
    ..aOM<GroupDissolvedPayload>(4, _omitFieldNames ? '' : 'groupDissolved',
        subBuilder: GroupDissolvedPayload.$_createMessage)
    ..aOM<PersonalRoomHeadPayload>(5, _omitFieldNames ? '' : 'roomHead',
        subBuilder: PersonalRoomHeadPayload.$_createMessage)
    ..aOM<PersonalRelationshipPayload>(6, _omitFieldNames ? '' : 'relationship',
        subBuilder: PersonalRelationshipPayload.$_createMessage)
    ..aOM<PersonalUserBlockPayload>(7, _omitFieldNames ? '' : 'userBlock',
        subBuilder: PersonalUserBlockPayload.$_createMessage)
    ..aOM<PersonalStrangerMessagePermissionPayload>(
        8, _omitFieldNames ? '' : 'strangerMessagePermission',
        subBuilder: PersonalStrangerMessagePermissionPayload.$_createMessage)
    ..aOM<PersonalUserAddPermissionPayload>(
        9, _omitFieldNames ? '' : 'userAddPermission',
        subBuilder: PersonalUserAddPermissionPayload.$_createMessage)
    ..aOM<PersonalLiveActivityPreferencesPayload>(
        10, _omitFieldNames ? '' : 'liveActivityPreferences',
        subBuilder: PersonalLiveActivityPreferencesPayload.$_createMessage)
    ..aOM<PersonalReadReceiptPreferencesPayload>(
        11, _omitFieldNames ? '' : 'readReceiptPreferences',
        subBuilder: PersonalReadReceiptPreferencesPayload.$_createMessage)
    ..aOM<PersonalDirectReadReceiptPayload>(
        12, _omitFieldNames ? '' : 'directReadReceipt',
        subBuilder: PersonalDirectReadReceiptPayload.$_createMessage)
    ..aOM<PersonalOwnReadWatermarkPayload>(
        13, _omitFieldNames ? '' : 'ownReadWatermark',
        subBuilder: PersonalOwnReadWatermarkPayload.$_createMessage)
    ..aOM<PersonalConversationStatePayload>(
        14, _omitFieldNames ? '' : 'conversationState',
        subBuilder: PersonalConversationStatePayload.$_createMessage)
    ..aOM<PersonalFavoriteSnapshotChangePayload>(
        15, _omitFieldNames ? '' : 'favoriteSnapshot',
        subBuilder: PersonalFavoriteSnapshotChangePayload.$_createMessage)
    ..aOM<PersonalContactAliasInvalidationPayload>(
        16, _omitFieldNames ? '' : 'contactAlias',
        subBuilder: PersonalContactAliasInvalidationPayload.$_createMessage)
    ..aOM<PersonalDirectRoomProfilePayload>(
        17, _omitFieldNames ? '' : 'directRoomProfile',
        subBuilder: PersonalDirectRoomProfilePayload.$_createMessage)
    ..aOM<PersonalTimelineActivityPayload>(
        18, _omitFieldNames ? '' : 'timelineActivity',
        subBuilder: PersonalTimelineActivityPayload.$_createMessage)
    ..aOM<PersonalDirectSendingCapabilityPayload>(
        19, _omitFieldNames ? '' : 'directSendingCapability',
        subBuilder: PersonalDirectSendingCapabilityPayload.$_createMessage)
    ..aOM<PersonalProfileInvalidationPayload>(
        20, _omitFieldNames ? '' : 'profileInvalidation',
        subBuilder: PersonalProfileInvalidationPayload.$_createMessage)
    ..aOM<DirectReadReceiptCandidatePayload>(
        21, _omitFieldNames ? '' : 'directReadReceiptCandidate',
        subBuilder: DirectReadReceiptCandidatePayload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalSyncPayload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PersonalSyncPayload copyWith(void Function(PersonalSyncPayload) updates) =>
      super.copyWith((message) => updates(message as PersonalSyncPayload))
          as PersonalSyncPayload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use PersonalSyncPayload() / PersonalSyncPayload.new instead')
  static PersonalSyncPayload create() => PersonalSyncPayload._();
  static $pb.GeneratedMessage $_createMessage() => PersonalSyncPayload._();
  @$core.override
  PersonalSyncPayload createEmptyInstance() => PersonalSyncPayload._();
  @$core.pragma('dart2js:noInline')
  static PersonalSyncPayload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PersonalSyncPayload>(
          PersonalSyncPayload.$_createMessage);
  static PersonalSyncPayload? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  @$pb.TagNumber(8)
  @$pb.TagNumber(9)
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  PersonalSyncPayload_Kind whichKind() =>
      _PersonalSyncPayload_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  @$pb.TagNumber(8)
  @$pb.TagNumber(9)
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  GroupCreatedPayload get groupCreated => $_getN(0);
  @$pb.TagNumber(1)
  set groupCreated(GroupCreatedPayload value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroupCreated() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroupCreated() => $_clearField(1);
  @$pb.TagNumber(1)
  GroupCreatedPayload ensureGroupCreated() => $_ensure(0);

  @$pb.TagNumber(2)
  GroupMembershipChangedPayload get membershipChanged => $_getN(1);
  @$pb.TagNumber(2)
  set membershipChanged(GroupMembershipChangedPayload value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMembershipChanged() => $_has(1);
  @$pb.TagNumber(2)
  void clearMembershipChanged() => $_clearField(2);
  @$pb.TagNumber(2)
  GroupMembershipChangedPayload ensureMembershipChanged() => $_ensure(1);

  @$pb.TagNumber(3)
  GroupOwnershipTransferredPayload get ownershipTransferred => $_getN(2);
  @$pb.TagNumber(3)
  set ownershipTransferred(GroupOwnershipTransferredPayload value) =>
      $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasOwnershipTransferred() => $_has(2);
  @$pb.TagNumber(3)
  void clearOwnershipTransferred() => $_clearField(3);
  @$pb.TagNumber(3)
  GroupOwnershipTransferredPayload ensureOwnershipTransferred() => $_ensure(2);

  @$pb.TagNumber(4)
  GroupDissolvedPayload get groupDissolved => $_getN(3);
  @$pb.TagNumber(4)
  set groupDissolved(GroupDissolvedPayload value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasGroupDissolved() => $_has(3);
  @$pb.TagNumber(4)
  void clearGroupDissolved() => $_clearField(4);
  @$pb.TagNumber(4)
  GroupDissolvedPayload ensureGroupDissolved() => $_ensure(3);

  @$pb.TagNumber(5)
  PersonalRoomHeadPayload get roomHead => $_getN(4);
  @$pb.TagNumber(5)
  set roomHead(PersonalRoomHeadPayload value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomHead() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomHead() => $_clearField(5);
  @$pb.TagNumber(5)
  PersonalRoomHeadPayload ensureRoomHead() => $_ensure(4);

  @$pb.TagNumber(6)
  PersonalRelationshipPayload get relationship => $_getN(5);
  @$pb.TagNumber(6)
  set relationship(PersonalRelationshipPayload value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasRelationship() => $_has(5);
  @$pb.TagNumber(6)
  void clearRelationship() => $_clearField(6);
  @$pb.TagNumber(6)
  PersonalRelationshipPayload ensureRelationship() => $_ensure(5);

  @$pb.TagNumber(7)
  PersonalUserBlockPayload get userBlock => $_getN(6);
  @$pb.TagNumber(7)
  set userBlock(PersonalUserBlockPayload value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasUserBlock() => $_has(6);
  @$pb.TagNumber(7)
  void clearUserBlock() => $_clearField(7);
  @$pb.TagNumber(7)
  PersonalUserBlockPayload ensureUserBlock() => $_ensure(6);

  @$pb.TagNumber(8)
  PersonalStrangerMessagePermissionPayload get strangerMessagePermission =>
      $_getN(7);
  @$pb.TagNumber(8)
  set strangerMessagePermission(
          PersonalStrangerMessagePermissionPayload value) =>
      $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasStrangerMessagePermission() => $_has(7);
  @$pb.TagNumber(8)
  void clearStrangerMessagePermission() => $_clearField(8);
  @$pb.TagNumber(8)
  PersonalStrangerMessagePermissionPayload ensureStrangerMessagePermission() =>
      $_ensure(7);

  @$pb.TagNumber(9)
  PersonalUserAddPermissionPayload get userAddPermission => $_getN(8);
  @$pb.TagNumber(9)
  set userAddPermission(PersonalUserAddPermissionPayload value) =>
      $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasUserAddPermission() => $_has(8);
  @$pb.TagNumber(9)
  void clearUserAddPermission() => $_clearField(9);
  @$pb.TagNumber(9)
  PersonalUserAddPermissionPayload ensureUserAddPermission() => $_ensure(8);

  @$pb.TagNumber(10)
  PersonalLiveActivityPreferencesPayload get liveActivityPreferences =>
      $_getN(9);
  @$pb.TagNumber(10)
  set liveActivityPreferences(PersonalLiveActivityPreferencesPayload value) =>
      $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasLiveActivityPreferences() => $_has(9);
  @$pb.TagNumber(10)
  void clearLiveActivityPreferences() => $_clearField(10);
  @$pb.TagNumber(10)
  PersonalLiveActivityPreferencesPayload ensureLiveActivityPreferences() =>
      $_ensure(9);

  @$pb.TagNumber(11)
  PersonalReadReceiptPreferencesPayload get readReceiptPreferences =>
      $_getN(10);
  @$pb.TagNumber(11)
  set readReceiptPreferences(PersonalReadReceiptPreferencesPayload value) =>
      $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasReadReceiptPreferences() => $_has(10);
  @$pb.TagNumber(11)
  void clearReadReceiptPreferences() => $_clearField(11);
  @$pb.TagNumber(11)
  PersonalReadReceiptPreferencesPayload ensureReadReceiptPreferences() =>
      $_ensure(10);

  @$pb.TagNumber(12)
  PersonalDirectReadReceiptPayload get directReadReceipt => $_getN(11);
  @$pb.TagNumber(12)
  set directReadReceipt(PersonalDirectReadReceiptPayload value) =>
      $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasDirectReadReceipt() => $_has(11);
  @$pb.TagNumber(12)
  void clearDirectReadReceipt() => $_clearField(12);
  @$pb.TagNumber(12)
  PersonalDirectReadReceiptPayload ensureDirectReadReceipt() => $_ensure(11);

  @$pb.TagNumber(13)
  PersonalOwnReadWatermarkPayload get ownReadWatermark => $_getN(12);
  @$pb.TagNumber(13)
  set ownReadWatermark(PersonalOwnReadWatermarkPayload value) =>
      $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasOwnReadWatermark() => $_has(12);
  @$pb.TagNumber(13)
  void clearOwnReadWatermark() => $_clearField(13);
  @$pb.TagNumber(13)
  PersonalOwnReadWatermarkPayload ensureOwnReadWatermark() => $_ensure(12);

  @$pb.TagNumber(14)
  PersonalConversationStatePayload get conversationState => $_getN(13);
  @$pb.TagNumber(14)
  set conversationState(PersonalConversationStatePayload value) =>
      $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasConversationState() => $_has(13);
  @$pb.TagNumber(14)
  void clearConversationState() => $_clearField(14);
  @$pb.TagNumber(14)
  PersonalConversationStatePayload ensureConversationState() => $_ensure(13);

  @$pb.TagNumber(15)
  PersonalFavoriteSnapshotChangePayload get favoriteSnapshot => $_getN(14);
  @$pb.TagNumber(15)
  set favoriteSnapshot(PersonalFavoriteSnapshotChangePayload value) =>
      $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasFavoriteSnapshot() => $_has(14);
  @$pb.TagNumber(15)
  void clearFavoriteSnapshot() => $_clearField(15);
  @$pb.TagNumber(15)
  PersonalFavoriteSnapshotChangePayload ensureFavoriteSnapshot() =>
      $_ensure(14);

  @$pb.TagNumber(16)
  PersonalContactAliasInvalidationPayload get contactAlias => $_getN(15);
  @$pb.TagNumber(16)
  set contactAlias(PersonalContactAliasInvalidationPayload value) =>
      $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasContactAlias() => $_has(15);
  @$pb.TagNumber(16)
  void clearContactAlias() => $_clearField(16);
  @$pb.TagNumber(16)
  PersonalContactAliasInvalidationPayload ensureContactAlias() => $_ensure(15);

  @$pb.TagNumber(17)
  PersonalDirectRoomProfilePayload get directRoomProfile => $_getN(16);
  @$pb.TagNumber(17)
  set directRoomProfile(PersonalDirectRoomProfilePayload value) =>
      $_setField(17, value);
  @$pb.TagNumber(17)
  $core.bool hasDirectRoomProfile() => $_has(16);
  @$pb.TagNumber(17)
  void clearDirectRoomProfile() => $_clearField(17);
  @$pb.TagNumber(17)
  PersonalDirectRoomProfilePayload ensureDirectRoomProfile() => $_ensure(16);

  @$pb.TagNumber(18)
  PersonalTimelineActivityPayload get timelineActivity => $_getN(17);
  @$pb.TagNumber(18)
  set timelineActivity(PersonalTimelineActivityPayload value) =>
      $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasTimelineActivity() => $_has(17);
  @$pb.TagNumber(18)
  void clearTimelineActivity() => $_clearField(18);
  @$pb.TagNumber(18)
  PersonalTimelineActivityPayload ensureTimelineActivity() => $_ensure(17);

  @$pb.TagNumber(19)
  PersonalDirectSendingCapabilityPayload get directSendingCapability =>
      $_getN(18);
  @$pb.TagNumber(19)
  set directSendingCapability(PersonalDirectSendingCapabilityPayload value) =>
      $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasDirectSendingCapability() => $_has(18);
  @$pb.TagNumber(19)
  void clearDirectSendingCapability() => $_clearField(19);
  @$pb.TagNumber(19)
  PersonalDirectSendingCapabilityPayload ensureDirectSendingCapability() =>
      $_ensure(18);

  @$pb.TagNumber(20)
  PersonalProfileInvalidationPayload get profileInvalidation => $_getN(19);
  @$pb.TagNumber(20)
  set profileInvalidation(PersonalProfileInvalidationPayload value) =>
      $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasProfileInvalidation() => $_has(19);
  @$pb.TagNumber(20)
  void clearProfileInvalidation() => $_clearField(20);
  @$pb.TagNumber(20)
  PersonalProfileInvalidationPayload ensureProfileInvalidation() =>
      $_ensure(19);

  @$pb.TagNumber(21)
  DirectReadReceiptCandidatePayload get directReadReceiptCandidate =>
      $_getN(20);
  @$pb.TagNumber(21)
  set directReadReceiptCandidate(DirectReadReceiptCandidatePayload value) =>
      $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasDirectReadReceiptCandidate() => $_has(20);
  @$pb.TagNumber(21)
  void clearDirectReadReceiptCandidate() => $_clearField(21);
  @$pb.TagNumber(21)
  DirectReadReceiptCandidatePayload ensureDirectReadReceiptCandidate() =>
      $_ensure(20);
}

class SyncPull extends $pb.GeneratedMessage {
  factory SyncPull({
    $core.String? syncToken,
    $core.int? maxRecords,
    $core.bool? requireSnapshot,
    $fixnum.Int64? localGeneration,
    $fixnum.Int64? appliedSequence,
  }) {
    final result = SyncPull._();
    if (syncToken != null) result.syncToken = syncToken;
    if (maxRecords != null) result.maxRecords = maxRecords;
    if (requireSnapshot != null) result.requireSnapshot = requireSnapshot;
    if (localGeneration != null) result.localGeneration = localGeneration;
    if (appliedSequence != null) result.appliedSequence = appliedSequence;
    return result;
  }

  SyncPull._();

  factory SyncPull.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncPull()..mergeFromBuffer(data, registry);
  factory SyncPull.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncPull()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncPull',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SyncPull.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'syncToken')
    ..aI(2, _omitFieldNames ? '' : 'maxRecords', fieldType: $pb.PbFieldType.OU3)
    ..aOB(3, _omitFieldNames ? '' : 'requireSnapshot')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'localGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'appliedSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncPull clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncPull copyWith(void Function(SyncPull) updates) =>
      super.copyWith((message) => updates(message as SyncPull)) as SyncPull;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncPull() / SyncPull.new instead')
  static SyncPull create() => SyncPull._();
  static $pb.GeneratedMessage $_createMessage() => SyncPull._();
  @$core.override
  SyncPull createEmptyInstance() => SyncPull._();
  @$core.pragma('dart2js:noInline')
  static SyncPull getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SyncPull>(SyncPull.$_createMessage);
  static SyncPull? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get syncToken => $_getSZ(0);
  @$pb.TagNumber(1)
  set syncToken($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSyncToken() => $_has(0);
  @$pb.TagNumber(1)
  void clearSyncToken() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get maxRecords => $_getIZ(1);
  @$pb.TagNumber(2)
  set maxRecords($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMaxRecords() => $_has(1);
  @$pb.TagNumber(2)
  void clearMaxRecords() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get requireSnapshot => $_getBF(2);
  @$pb.TagNumber(3)
  set requireSnapshot($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRequireSnapshot() => $_has(2);
  @$pb.TagNumber(3)
  void clearRequireSnapshot() => $_clearField(3);

  /// Both fields are required. An empty store starts at (1, 0).
  @$pb.TagNumber(4)
  $fixnum.Int64 get localGeneration => $_getI64(3);
  @$pb.TagNumber(4)
  set localGeneration($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLocalGeneration() => $_has(3);
  @$pb.TagNumber(4)
  void clearLocalGeneration() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get appliedSequence => $_getI64(4);
  @$pb.TagNumber(5)
  set appliedSequence($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAppliedSequence() => $_has(4);
  @$pb.TagNumber(5)
  void clearAppliedSequence() => $_clearField(5);
}

class SyncRecord extends $pb.GeneratedMessage {
  factory SyncRecord({
    $fixnum.Int64? userSyncSequence,
    $core.List<$core.int>? sourceEventId,
    PersonalSyncPayload? payload,
  }) {
    final result = SyncRecord._();
    if (userSyncSequence != null) result.userSyncSequence = userSyncSequence;
    if (sourceEventId != null) result.sourceEventId = sourceEventId;
    if (payload != null) result.payload = payload;
    return result;
  }

  SyncRecord._();

  factory SyncRecord.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncRecord()..mergeFromBuffer(data, registry);
  factory SyncRecord.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncRecord()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncRecord',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SyncRecord.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'userSyncSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'sourceEventId', $pb.PbFieldType.OY)
    ..aOM<PersonalSyncPayload>(3, _omitFieldNames ? '' : 'payload',
        subBuilder: PersonalSyncPayload.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncRecord clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncRecord copyWith(void Function(SyncRecord) updates) =>
      super.copyWith((message) => updates(message as SyncRecord)) as SyncRecord;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncRecord() / SyncRecord.new instead')
  static SyncRecord create() => SyncRecord._();
  static $pb.GeneratedMessage $_createMessage() => SyncRecord._();
  @$core.override
  SyncRecord createEmptyInstance() => SyncRecord._();
  @$core.pragma('dart2js:noInline')
  static SyncRecord getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SyncRecord>(SyncRecord.$_createMessage);
  static SyncRecord? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get userSyncSequence => $_getI64(0);
  @$pb.TagNumber(1)
  set userSyncSequence($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserSyncSequence() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserSyncSequence() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get sourceEventId => $_getN(1);
  @$pb.TagNumber(2)
  set sourceEventId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSourceEventId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSourceEventId() => $_clearField(2);

  @$pb.TagNumber(3)
  PersonalSyncPayload get payload => $_getN(2);
  @$pb.TagNumber(3)
  set payload(PersonalSyncPayload value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasPayload() => $_has(2);
  @$pb.TagNumber(3)
  void clearPayload() => $_clearField(3);
  @$pb.TagNumber(3)
  PersonalSyncPayload ensurePayload() => $_ensure(2);
}

class SyncBatch extends $pb.GeneratedMessage {
  factory SyncBatch({
    $fixnum.Int64? generation,
    $core.Iterable<SyncRecord>? records,
    $core.String? nextSyncToken,
    $core.String? syncReceipt,
    $core.bool? hasMore,
    $core.String? capabilityProfile,
  }) {
    final result = SyncBatch._();
    if (generation != null) result.generation = generation;
    if (records != null) result.records.addAll(records);
    if (nextSyncToken != null) result.nextSyncToken = nextSyncToken;
    if (syncReceipt != null) result.syncReceipt = syncReceipt;
    if (hasMore != null) result.hasMore = hasMore;
    if (capabilityProfile != null) result.capabilityProfile = capabilityProfile;
    return result;
  }

  SyncBatch._();

  factory SyncBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncBatch()..mergeFromBuffer(data, registry);
  factory SyncBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SyncBatch.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPM<SyncRecord>(2, _omitFieldNames ? '' : 'records',
        subBuilder: SyncRecord.$_createMessage)
    ..aOS(3, _omitFieldNames ? '' : 'nextSyncToken')
    ..aOS(4, _omitFieldNames ? '' : 'syncReceipt')
    ..aOB(5, _omitFieldNames ? '' : 'hasMore')
    ..aOS(6, _omitFieldNames ? '' : 'capabilityProfile')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncBatch copyWith(void Function(SyncBatch) updates) =>
      super.copyWith((message) => updates(message as SyncBatch)) as SyncBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncBatch() / SyncBatch.new instead')
  static SyncBatch create() => SyncBatch._();
  static $pb.GeneratedMessage $_createMessage() => SyncBatch._();
  @$core.override
  SyncBatch createEmptyInstance() => SyncBatch._();
  @$core.pragma('dart2js:noInline')
  static SyncBatch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SyncBatch>(SyncBatch.$_createMessage);
  static SyncBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get generation => $_getI64(0);
  @$pb.TagNumber(1)
  set generation($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasGeneration() => $_has(0);
  @$pb.TagNumber(1)
  void clearGeneration() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<SyncRecord> get records => $_getList(1);

  @$pb.TagNumber(3)
  $core.String get nextSyncToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set nextSyncToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNextSyncToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearNextSyncToken() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get syncReceipt => $_getSZ(3);
  @$pb.TagNumber(4)
  set syncReceipt($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSyncReceipt() => $_has(3);
  @$pb.TagNumber(4)
  void clearSyncReceipt() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get hasMore => $_getBF(4);
  @$pb.TagNumber(5)
  set hasMore($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHasMore() => $_has(4);
  @$pb.TagNumber(5)
  void clearHasMore() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get capabilityProfile => $_getSZ(5);
  @$pb.TagNumber(6)
  set capabilityProfile($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCapabilityProfile() => $_has(5);
  @$pb.TagNumber(6)
  void clearCapabilityProfile() => $_clearField(6);
}

class SyncAck extends $pb.GeneratedMessage {
  factory SyncAck({
    $fixnum.Int64? generation,
    $fixnum.Int64? highestContiguousSequence,
    $core.String? syncReceipt,
  }) {
    final result = SyncAck._();
    if (generation != null) result.generation = generation;
    if (highestContiguousSequence != null)
      result.highestContiguousSequence = highestContiguousSequence;
    if (syncReceipt != null) result.syncReceipt = syncReceipt;
    return result;
  }

  SyncAck._();

  factory SyncAck.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncAck()..mergeFromBuffer(data, registry);
  factory SyncAck.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncAck()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncAck',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SyncAck.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'highestContiguousSequence',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(3, _omitFieldNames ? '' : 'syncReceipt')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncAck clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncAck copyWith(void Function(SyncAck) updates) =>
      super.copyWith((message) => updates(message as SyncAck)) as SyncAck;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncAck() / SyncAck.new instead')
  static SyncAck create() => SyncAck._();
  static $pb.GeneratedMessage $_createMessage() => SyncAck._();
  @$core.override
  SyncAck createEmptyInstance() => SyncAck._();
  @$core.pragma('dart2js:noInline')
  static SyncAck getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SyncAck>(SyncAck.$_createMessage);
  static SyncAck? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get generation => $_getI64(0);
  @$pb.TagNumber(1)
  set generation($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasGeneration() => $_has(0);
  @$pb.TagNumber(1)
  void clearGeneration() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get highestContiguousSequence => $_getI64(1);
  @$pb.TagNumber(2)
  set highestContiguousSequence($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHighestContiguousSequence() => $_has(1);
  @$pb.TagNumber(2)
  void clearHighestContiguousSequence() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get syncReceipt => $_getSZ(2);
  @$pb.TagNumber(3)
  set syncReceipt($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSyncReceipt() => $_has(2);
  @$pb.TagNumber(3)
  void clearSyncReceipt() => $_clearField(3);
}

class ResetRequired extends $pb.GeneratedMessage {
  factory ResetRequired({
    $core.List<$core.int>? snapshotId,
    $fixnum.Int64? generation,
    $fixnum.Int64? baseUserSyncSequence,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = ResetRequired._();
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (generation != null) result.generation = generation;
    if (baseUserSyncSequence != null)
      result.baseUserSyncSequence = baseUserSyncSequence;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  ResetRequired._();

  factory ResetRequired.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResetRequired()..mergeFromBuffer(data, registry);
  factory ResetRequired.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResetRequired()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResetRequired',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: ResetRequired.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'snapshotId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'baseUserSyncSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResetRequired clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResetRequired copyWith(void Function(ResetRequired) updates) =>
      super.copyWith((message) => updates(message as ResetRequired))
          as ResetRequired;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ResetRequired() / ResetRequired.new instead')
  static ResetRequired create() => ResetRequired._();
  static $pb.GeneratedMessage $_createMessage() => ResetRequired._();
  @$core.override
  ResetRequired createEmptyInstance() => ResetRequired._();
  @$core.pragma('dart2js:noInline')
  static ResetRequired getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ResetRequired>(
          ResetRequired.$_createMessage);
  static ResetRequired? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get snapshotId => $_getN(0);
  @$pb.TagNumber(1)
  set snapshotId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshotId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshotId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get generation => $_getI64(1);
  @$pb.TagNumber(2)
  set generation($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get baseUserSyncSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set baseUserSyncSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBaseUserSyncSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearBaseUserSyncSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expiresAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAtMs() => $_clearField(4);
}

class SnapshotAck extends $pb.GeneratedMessage {
  factory SnapshotAck({
    $core.List<$core.int>? snapshotId,
    $fixnum.Int64? generation,
    $fixnum.Int64? baseUserSyncSequence,
    $core.String? snapshotReceipt,
  }) {
    final result = SnapshotAck._();
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (generation != null) result.generation = generation;
    if (baseUserSyncSequence != null)
      result.baseUserSyncSequence = baseUserSyncSequence;
    if (snapshotReceipt != null) result.snapshotReceipt = snapshotReceipt;
    return result;
  }

  SnapshotAck._();

  factory SnapshotAck.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotAck()..mergeFromBuffer(data, registry);
  factory SnapshotAck.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotAck()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SnapshotAck',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SnapshotAck.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'snapshotId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'baseUserSyncSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(4, _omitFieldNames ? '' : 'snapshotReceipt')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotAck clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotAck copyWith(void Function(SnapshotAck) updates) =>
      super.copyWith((message) => updates(message as SnapshotAck))
          as SnapshotAck;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SnapshotAck() / SnapshotAck.new instead')
  static SnapshotAck create() => SnapshotAck._();
  static $pb.GeneratedMessage $_createMessage() => SnapshotAck._();
  @$core.override
  SnapshotAck createEmptyInstance() => SnapshotAck._();
  @$core.pragma('dart2js:noInline')
  static SnapshotAck getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SnapshotAck>(
          SnapshotAck.$_createMessage);
  static SnapshotAck? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get snapshotId => $_getN(0);
  @$pb.TagNumber(1)
  set snapshotId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshotId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshotId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get generation => $_getI64(1);
  @$pb.TagNumber(2)
  set generation($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get baseUserSyncSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set baseUserSyncSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBaseUserSyncSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearBaseUserSyncSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get snapshotReceipt => $_getSZ(3);
  @$pb.TagNumber(4)
  set snapshotReceipt($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSnapshotReceipt() => $_has(3);
  @$pb.TagNumber(4)
  void clearSnapshotReceipt() => $_clearField(4);
}

class SyncSnapshot extends $pb.GeneratedMessage {
  factory SyncSnapshot({
    $core.List<$core.int>? snapshotId,
    $fixnum.Int64? generation,
  }) {
    final result = SyncSnapshot._();
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (generation != null) result.generation = generation;
    return result;
  }

  SyncSnapshot._();

  factory SyncSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncSnapshot()..mergeFromBuffer(data, registry);
  factory SyncSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SyncSnapshot.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'snapshotId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncSnapshot copyWith(void Function(SyncSnapshot) updates) =>
      super.copyWith((message) => updates(message as SyncSnapshot))
          as SyncSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncSnapshot() / SyncSnapshot.new instead')
  static SyncSnapshot create() => SyncSnapshot._();
  static $pb.GeneratedMessage $_createMessage() => SyncSnapshot._();
  @$core.override
  SyncSnapshot createEmptyInstance() => SyncSnapshot._();
  @$core.pragma('dart2js:noInline')
  static SyncSnapshot getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SyncSnapshot>(
          SyncSnapshot.$_createMessage);
  static SyncSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get snapshotId => $_getN(0);
  @$pb.TagNumber(1)
  set snapshotId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshotId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshotId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get generation => $_getI64(1);
  @$pb.TagNumber(2)
  set generation($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeneration() => $_clearField(2);
}

class SnapshotManifest extends $pb.GeneratedMessage {
  factory SnapshotManifest({
    $core.List<$core.int>? snapshotId,
    $fixnum.Int64? generation,
    $fixnum.Int64? baseUserSyncSequence,
    $core.List<$core.int>? rootDigest,
    $core.int? schemaVersion,
    $core.String? capabilityProfile,
    $core.int? pageCount,
    $fixnum.Int64? totalItems,
    $fixnum.Int64? totalBytes,
    $core.String? nextSyncToken,
    $core.String? syncReceipt,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = SnapshotManifest._();
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (generation != null) result.generation = generation;
    if (baseUserSyncSequence != null)
      result.baseUserSyncSequence = baseUserSyncSequence;
    if (rootDigest != null) result.rootDigest = rootDigest;
    if (schemaVersion != null) result.schemaVersion = schemaVersion;
    if (capabilityProfile != null) result.capabilityProfile = capabilityProfile;
    if (pageCount != null) result.pageCount = pageCount;
    if (totalItems != null) result.totalItems = totalItems;
    if (totalBytes != null) result.totalBytes = totalBytes;
    if (nextSyncToken != null) result.nextSyncToken = nextSyncToken;
    if (syncReceipt != null) result.syncReceipt = syncReceipt;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  SnapshotManifest._();

  factory SnapshotManifest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotManifest()..mergeFromBuffer(data, registry);
  factory SnapshotManifest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotManifest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SnapshotManifest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SnapshotManifest.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'snapshotId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'baseUserSyncSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'rootDigest', $pb.PbFieldType.OY)
    ..aI(5, _omitFieldNames ? '' : 'schemaVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..aOS(6, _omitFieldNames ? '' : 'capabilityProfile')
    ..aI(7, _omitFieldNames ? '' : 'pageCount', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'totalItems', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        9, _omitFieldNames ? '' : 'totalBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(10, _omitFieldNames ? '' : 'nextSyncToken')
    ..aOS(11, _omitFieldNames ? '' : 'syncReceipt')
    ..aInt64(12, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotManifest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotManifest copyWith(void Function(SnapshotManifest) updates) =>
      super.copyWith((message) => updates(message as SnapshotManifest))
          as SnapshotManifest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SnapshotManifest() / SnapshotManifest.new instead')
  static SnapshotManifest create() => SnapshotManifest._();
  static $pb.GeneratedMessage $_createMessage() => SnapshotManifest._();
  @$core.override
  SnapshotManifest createEmptyInstance() => SnapshotManifest._();
  @$core.pragma('dart2js:noInline')
  static SnapshotManifest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SnapshotManifest>(
          SnapshotManifest.$_createMessage);
  static SnapshotManifest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get snapshotId => $_getN(0);
  @$pb.TagNumber(1)
  set snapshotId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshotId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshotId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get generation => $_getI64(1);
  @$pb.TagNumber(2)
  set generation($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get baseUserSyncSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set baseUserSyncSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBaseUserSyncSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearBaseUserSyncSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get rootDigest => $_getN(3);
  @$pb.TagNumber(4)
  set rootDigest($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRootDigest() => $_has(3);
  @$pb.TagNumber(4)
  void clearRootDigest() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get schemaVersion => $_getIZ(4);
  @$pb.TagNumber(5)
  set schemaVersion($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSchemaVersion() => $_has(4);
  @$pb.TagNumber(5)
  void clearSchemaVersion() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get capabilityProfile => $_getSZ(5);
  @$pb.TagNumber(6)
  set capabilityProfile($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCapabilityProfile() => $_has(5);
  @$pb.TagNumber(6)
  void clearCapabilityProfile() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get pageCount => $_getIZ(6);
  @$pb.TagNumber(7)
  set pageCount($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasPageCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearPageCount() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get totalItems => $_getI64(7);
  @$pb.TagNumber(8)
  set totalItems($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTotalItems() => $_has(7);
  @$pb.TagNumber(8)
  void clearTotalItems() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get totalBytes => $_getI64(8);
  @$pb.TagNumber(9)
  set totalBytes($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasTotalBytes() => $_has(8);
  @$pb.TagNumber(9)
  void clearTotalBytes() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.String get nextSyncToken => $_getSZ(9);
  @$pb.TagNumber(10)
  set nextSyncToken($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasNextSyncToken() => $_has(9);
  @$pb.TagNumber(10)
  void clearNextSyncToken() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get syncReceipt => $_getSZ(10);
  @$pb.TagNumber(11)
  set syncReceipt($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasSyncReceipt() => $_has(10);
  @$pb.TagNumber(11)
  void clearSyncReceipt() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get expiresAtMs => $_getI64(11);
  @$pb.TagNumber(12)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasExpiresAtMs() => $_has(11);
  @$pb.TagNumber(12)
  void clearExpiresAtMs() => $_clearField(12);
}

class SnapshotPagePull extends $pb.GeneratedMessage {
  factory SnapshotPagePull({
    $core.List<$core.int>? snapshotId,
    $fixnum.Int64? generation,
    $core.List<$core.int>? rootDigest,
    $core.int? pageIndex,
  }) {
    final result = SnapshotPagePull._();
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (generation != null) result.generation = generation;
    if (rootDigest != null) result.rootDigest = rootDigest;
    if (pageIndex != null) result.pageIndex = pageIndex;
    return result;
  }

  SnapshotPagePull._();

  factory SnapshotPagePull.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotPagePull()..mergeFromBuffer(data, registry);
  factory SnapshotPagePull.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotPagePull()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SnapshotPagePull',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SnapshotPagePull.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'snapshotId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'rootDigest', $pb.PbFieldType.OY)
    ..aI(4, _omitFieldNames ? '' : 'pageIndex', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotPagePull clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotPagePull copyWith(void Function(SnapshotPagePull) updates) =>
      super.copyWith((message) => updates(message as SnapshotPagePull))
          as SnapshotPagePull;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SnapshotPagePull() / SnapshotPagePull.new instead')
  static SnapshotPagePull create() => SnapshotPagePull._();
  static $pb.GeneratedMessage $_createMessage() => SnapshotPagePull._();
  @$core.override
  SnapshotPagePull createEmptyInstance() => SnapshotPagePull._();
  @$core.pragma('dart2js:noInline')
  static SnapshotPagePull getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SnapshotPagePull>(
          SnapshotPagePull.$_createMessage);
  static SnapshotPagePull? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get snapshotId => $_getN(0);
  @$pb.TagNumber(1)
  set snapshotId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshotId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshotId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get generation => $_getI64(1);
  @$pb.TagNumber(2)
  set generation($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get rootDigest => $_getN(2);
  @$pb.TagNumber(3)
  set rootDigest($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRootDigest() => $_has(2);
  @$pb.TagNumber(3)
  void clearRootDigest() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get pageIndex => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageIndex($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageIndex() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageIndex() => $_clearField(4);
}

class SnapshotPage extends $pb.GeneratedMessage {
  factory SnapshotPage({
    $core.List<$core.int>? snapshotId,
    $fixnum.Int64? generation,
    $core.List<$core.int>? rootDigest,
    $core.int? pageIndex,
    SnapshotProjectionKind? firstProjectionKind,
    $core.String? firstEntityKey,
    SnapshotProjectionKind? lastProjectionKind,
    $core.String? lastEntityKey,
    $core.int? itemCount,
    $core.List<$core.int>? pageDigest,
    $core.List<$core.int>? payload,
  }) {
    final result = SnapshotPage._();
    if (snapshotId != null) result.snapshotId = snapshotId;
    if (generation != null) result.generation = generation;
    if (rootDigest != null) result.rootDigest = rootDigest;
    if (pageIndex != null) result.pageIndex = pageIndex;
    if (firstProjectionKind != null)
      result.firstProjectionKind = firstProjectionKind;
    if (firstEntityKey != null) result.firstEntityKey = firstEntityKey;
    if (lastProjectionKind != null)
      result.lastProjectionKind = lastProjectionKind;
    if (lastEntityKey != null) result.lastEntityKey = lastEntityKey;
    if (itemCount != null) result.itemCount = itemCount;
    if (pageDigest != null) result.pageDigest = pageDigest;
    if (payload != null) result.payload = payload;
    return result;
  }

  SnapshotPage._();

  factory SnapshotPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotPage()..mergeFromBuffer(data, registry);
  factory SnapshotPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SnapshotPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SnapshotPage.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'snapshotId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'generation', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'rootDigest', $pb.PbFieldType.OY)
    ..aI(4, _omitFieldNames ? '' : 'pageIndex', fieldType: $pb.PbFieldType.OU3)
    ..aE<SnapshotProjectionKind>(
        5, _omitFieldNames ? '' : 'firstProjectionKind',
        enumValues: SnapshotProjectionKind.values)
    ..aOS(6, _omitFieldNames ? '' : 'firstEntityKey')
    ..aE<SnapshotProjectionKind>(7, _omitFieldNames ? '' : 'lastProjectionKind',
        enumValues: SnapshotProjectionKind.values)
    ..aOS(8, _omitFieldNames ? '' : 'lastEntityKey')
    ..aI(9, _omitFieldNames ? '' : 'itemCount', fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        10, _omitFieldNames ? '' : 'pageDigest', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        11, _omitFieldNames ? '' : 'payload', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotPage copyWith(void Function(SnapshotPage) updates) =>
      super.copyWith((message) => updates(message as SnapshotPage))
          as SnapshotPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SnapshotPage() / SnapshotPage.new instead')
  static SnapshotPage create() => SnapshotPage._();
  static $pb.GeneratedMessage $_createMessage() => SnapshotPage._();
  @$core.override
  SnapshotPage createEmptyInstance() => SnapshotPage._();
  @$core.pragma('dart2js:noInline')
  static SnapshotPage getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SnapshotPage>(
          SnapshotPage.$_createMessage);
  static SnapshotPage? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get snapshotId => $_getN(0);
  @$pb.TagNumber(1)
  set snapshotId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnapshotId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnapshotId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get generation => $_getI64(1);
  @$pb.TagNumber(2)
  set generation($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get rootDigest => $_getN(2);
  @$pb.TagNumber(3)
  set rootDigest($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRootDigest() => $_has(2);
  @$pb.TagNumber(3)
  void clearRootDigest() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get pageIndex => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageIndex($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageIndex() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageIndex() => $_clearField(4);

  @$pb.TagNumber(5)
  SnapshotProjectionKind get firstProjectionKind => $_getN(4);
  @$pb.TagNumber(5)
  set firstProjectionKind(SnapshotProjectionKind value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasFirstProjectionKind() => $_has(4);
  @$pb.TagNumber(5)
  void clearFirstProjectionKind() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get firstEntityKey => $_getSZ(5);
  @$pb.TagNumber(6)
  set firstEntityKey($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasFirstEntityKey() => $_has(5);
  @$pb.TagNumber(6)
  void clearFirstEntityKey() => $_clearField(6);

  @$pb.TagNumber(7)
  SnapshotProjectionKind get lastProjectionKind => $_getN(6);
  @$pb.TagNumber(7)
  set lastProjectionKind(SnapshotProjectionKind value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasLastProjectionKind() => $_has(6);
  @$pb.TagNumber(7)
  void clearLastProjectionKind() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get lastEntityKey => $_getSZ(7);
  @$pb.TagNumber(8)
  set lastEntityKey($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasLastEntityKey() => $_has(7);
  @$pb.TagNumber(8)
  void clearLastEntityKey() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.int get itemCount => $_getIZ(8);
  @$pb.TagNumber(9)
  set itemCount($core.int value) => $_setUnsignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasItemCount() => $_has(8);
  @$pb.TagNumber(9)
  void clearItemCount() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.List<$core.int> get pageDigest => $_getN(9);
  @$pb.TagNumber(10)
  set pageDigest($core.List<$core.int> value) => $_setBytes(9, value);
  @$pb.TagNumber(10)
  $core.bool hasPageDigest() => $_has(9);
  @$pb.TagNumber(10)
  void clearPageDigest() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.List<$core.int> get payload => $_getN(10);
  @$pb.TagNumber(11)
  set payload($core.List<$core.int> value) => $_setBytes(10, value);
  @$pb.TagNumber(11)
  $core.bool hasPayload() => $_has(10);
  @$pb.TagNumber(11)
  void clearPayload() => $_clearField(11);
}

class SyncAvailable extends $pb.GeneratedMessage {
  factory SyncAvailable({
    $fixnum.Int64? eventId,
    $fixnum.Int64? highWatermark,
  }) {
    final result = SyncAvailable._();
    if (eventId != null) result.eventId = eventId;
    if (highWatermark != null) result.highWatermark = highWatermark;
    return result;
  }

  SyncAvailable._();

  factory SyncAvailable.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncAvailable()..mergeFromBuffer(data, registry);
  factory SyncAvailable.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncAvailable()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncAvailable',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: SyncAvailable.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'eventId', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'highWatermark', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncAvailable clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncAvailable copyWith(void Function(SyncAvailable) updates) =>
      super.copyWith((message) => updates(message as SyncAvailable))
          as SyncAvailable;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncAvailable() / SyncAvailable.new instead')
  static SyncAvailable create() => SyncAvailable._();
  static $pb.GeneratedMessage $_createMessage() => SyncAvailable._();
  @$core.override
  SyncAvailable createEmptyInstance() => SyncAvailable._();
  @$core.pragma('dart2js:noInline')
  static SyncAvailable getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SyncAvailable>(
          SyncAvailable.$_createMessage);
  static SyncAvailable? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get eventId => $_getI64(0);
  @$pb.TagNumber(1)
  set eventId($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEventId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEventId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get highWatermark => $_getI64(1);
  @$pb.TagNumber(2)
  set highWatermark($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHighWatermark() => $_has(1);
  @$pb.TagNumber(2)
  void clearHighWatermark() => $_clearField(2);
}

class Error extends $pb.GeneratedMessage {
  factory Error({
    $core.String? code,
    $core.bool? retryable,
    $core.int? retryAfterSeconds,
    $fixnum.Int64? currentRevision,
  }) {
    final result = Error._();
    if (code != null) result.code = code;
    if (retryable != null) result.retryable = retryable;
    if (retryAfterSeconds != null) result.retryAfterSeconds = retryAfterSeconds;
    if (currentRevision != null) result.currentRevision = currentRevision;
    return result;
  }

  Error._();

  factory Error.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Error()..mergeFromBuffer(data, registry);
  factory Error.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Error()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Error',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: Error.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'code')
    ..aOB(2, _omitFieldNames ? '' : 'retryable')
    ..aI(3, _omitFieldNames ? '' : 'retryAfterSeconds',
        fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'currentRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Error clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Error copyWith(void Function(Error) updates) =>
      super.copyWith((message) => updates(message as Error)) as Error;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Error() / Error.new instead')
  static Error create() => Error._();
  static $pb.GeneratedMessage $_createMessage() => Error._();
  @$core.override
  Error createEmptyInstance() => Error._();
  @$core.pragma('dart2js:noInline')
  static Error getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Error>(Error.$_createMessage);
  static Error? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get code => $_getSZ(0);
  @$pb.TagNumber(1)
  set code($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearCode() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get retryable => $_getBF(1);
  @$pb.TagNumber(2)
  set retryable($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRetryable() => $_has(1);
  @$pb.TagNumber(2)
  void clearRetryable() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get retryAfterSeconds => $_getIZ(2);
  @$pb.TagNumber(3)
  set retryAfterSeconds($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRetryAfterSeconds() => $_has(2);
  @$pb.TagNumber(3)
  void clearRetryAfterSeconds() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get currentRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set currentRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCurrentRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearCurrentRevision() => $_clearField(4);
}

class RoomLatestVisibleBatch extends $pb.GeneratedMessage {
  factory RoomLatestVisibleBatch({
    $core.Iterable<$core.List<$core.int>>? roomIds,
  }) {
    final result = RoomLatestVisibleBatch._();
    if (roomIds != null) result.roomIds.addAll(roomIds);
    return result;
  }

  RoomLatestVisibleBatch._();

  factory RoomLatestVisibleBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleBatch()..mergeFromBuffer(data, registry);
  factory RoomLatestVisibleBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomLatestVisibleBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomLatestVisibleBatch.$_createMessage)
    ..p<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomIds', $pb.PbFieldType.PY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleBatch copyWith(
          void Function(RoomLatestVisibleBatch) updates) =>
      super.copyWith((message) => updates(message as RoomLatestVisibleBatch))
          as RoomLatestVisibleBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomLatestVisibleBatch() / RoomLatestVisibleBatch.new instead')
  static RoomLatestVisibleBatch create() => RoomLatestVisibleBatch._();
  static $pb.GeneratedMessage $_createMessage() => RoomLatestVisibleBatch._();
  @$core.override
  RoomLatestVisibleBatch createEmptyInstance() => RoomLatestVisibleBatch._();
  @$core.pragma('dart2js:noInline')
  static RoomLatestVisibleBatch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomLatestVisibleBatch>(
          RoomLatestVisibleBatch.$_createMessage);
  static RoomLatestVisibleBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.List<$core.int>> get roomIds => $_getList(0);
}

class RoomLatestVisibleMessage extends $pb.GeneratedMessage {
  factory RoomLatestVisibleMessage({
    $core.List<$core.int>? messageId,
    $core.List<$core.int>? senderUserId,
    $fixnum.Int64? roomSequence,
    $fixnum.Int64? messageRevision,
    $core.String? preview,
    $core.int? mediaCount,
    $fixnum.Int64? createdAtMs,
  }) {
    final result = RoomLatestVisibleMessage._();
    if (messageId != null) result.messageId = messageId;
    if (senderUserId != null) result.senderUserId = senderUserId;
    if (roomSequence != null) result.roomSequence = roomSequence;
    if (messageRevision != null) result.messageRevision = messageRevision;
    if (preview != null) result.preview = preview;
    if (mediaCount != null) result.mediaCount = mediaCount;
    if (createdAtMs != null) result.createdAtMs = createdAtMs;
    return result;
  }

  RoomLatestVisibleMessage._();

  factory RoomLatestVisibleMessage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleMessage()..mergeFromBuffer(data, registry);
  factory RoomLatestVisibleMessage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleMessage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomLatestVisibleMessage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomLatestVisibleMessage.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'messageId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'senderUserId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'roomSequence', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'messageRevision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(5, _omitFieldNames ? '' : 'preview')
    ..aI(6, _omitFieldNames ? '' : 'mediaCount', fieldType: $pb.PbFieldType.OU3)
    ..aInt64(7, _omitFieldNames ? '' : 'createdAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleMessage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleMessage copyWith(
          void Function(RoomLatestVisibleMessage) updates) =>
      super.copyWith((message) => updates(message as RoomLatestVisibleMessage))
          as RoomLatestVisibleMessage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomLatestVisibleMessage() / RoomLatestVisibleMessage.new instead')
  static RoomLatestVisibleMessage create() => RoomLatestVisibleMessage._();
  static $pb.GeneratedMessage $_createMessage() => RoomLatestVisibleMessage._();
  @$core.override
  RoomLatestVisibleMessage createEmptyInstance() =>
      RoomLatestVisibleMessage._();
  @$core.pragma('dart2js:noInline')
  static RoomLatestVisibleMessage getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomLatestVisibleMessage>(
          RoomLatestVisibleMessage.$_createMessage);
  static RoomLatestVisibleMessage? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get messageId => $_getN(0);
  @$pb.TagNumber(1)
  set messageId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessageId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get senderUserId => $_getN(1);
  @$pb.TagNumber(2)
  set senderUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSenderUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSenderUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get roomSequence => $_getI64(2);
  @$pb.TagNumber(3)
  set roomSequence($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRoomSequence() => $_has(2);
  @$pb.TagNumber(3)
  void clearRoomSequence() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get messageRevision => $_getI64(3);
  @$pb.TagNumber(4)
  set messageRevision($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMessageRevision() => $_has(3);
  @$pb.TagNumber(4)
  void clearMessageRevision() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get preview => $_getSZ(4);
  @$pb.TagNumber(5)
  set preview($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPreview() => $_has(4);
  @$pb.TagNumber(5)
  void clearPreview() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get mediaCount => $_getIZ(5);
  @$pb.TagNumber(6)
  set mediaCount($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMediaCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearMediaCount() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get createdAtMs => $_getI64(6);
  @$pb.TagNumber(7)
  set createdAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasCreatedAtMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearCreatedAtMs() => $_clearField(7);
}

class RoomLatestVisibleSnapshot extends $pb.GeneratedMessage {
  factory RoomLatestVisibleSnapshot({
    $fixnum.Int64? ownerEpoch,
    $fixnum.Int64? viewerMembershipRevision,
    $fixnum.Int64? head,
    RoomLatestVisibleMessage? latest,
  }) {
    final result = RoomLatestVisibleSnapshot._();
    if (ownerEpoch != null) result.ownerEpoch = ownerEpoch;
    if (viewerMembershipRevision != null)
      result.viewerMembershipRevision = viewerMembershipRevision;
    if (head != null) result.head = head;
    if (latest != null) result.latest = latest;
    return result;
  }

  RoomLatestVisibleSnapshot._();

  factory RoomLatestVisibleSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleSnapshot()..mergeFromBuffer(data, registry);
  factory RoomLatestVisibleSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomLatestVisibleSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomLatestVisibleSnapshot.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'ownerEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'viewerMembershipRevision',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'head', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<RoomLatestVisibleMessage>(4, _omitFieldNames ? '' : 'latest',
        subBuilder: RoomLatestVisibleMessage.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleSnapshot copyWith(
          void Function(RoomLatestVisibleSnapshot) updates) =>
      super.copyWith((message) => updates(message as RoomLatestVisibleSnapshot))
          as RoomLatestVisibleSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomLatestVisibleSnapshot() / RoomLatestVisibleSnapshot.new instead')
  static RoomLatestVisibleSnapshot create() => RoomLatestVisibleSnapshot._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomLatestVisibleSnapshot._();
  @$core.override
  RoomLatestVisibleSnapshot createEmptyInstance() =>
      RoomLatestVisibleSnapshot._();
  @$core.pragma('dart2js:noInline')
  static RoomLatestVisibleSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomLatestVisibleSnapshot>(
          RoomLatestVisibleSnapshot.$_createMessage);
  static RoomLatestVisibleSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get ownerEpoch => $_getI64(0);
  @$pb.TagNumber(1)
  set ownerEpoch($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOwnerEpoch() => $_has(0);
  @$pb.TagNumber(1)
  void clearOwnerEpoch() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get viewerMembershipRevision => $_getI64(1);
  @$pb.TagNumber(2)
  set viewerMembershipRevision($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasViewerMembershipRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearViewerMembershipRevision() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get head => $_getI64(2);
  @$pb.TagNumber(3)
  set head($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHead() => $_has(2);
  @$pb.TagNumber(3)
  void clearHead() => $_clearField(3);

  @$pb.TagNumber(4)
  RoomLatestVisibleMessage get latest => $_getN(3);
  @$pb.TagNumber(4)
  set latest(RoomLatestVisibleMessage value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasLatest() => $_has(3);
  @$pb.TagNumber(4)
  void clearLatest() => $_clearField(4);
  @$pb.TagNumber(4)
  RoomLatestVisibleMessage ensureLatest() => $_ensure(3);
}

enum RoomLatestVisibleResult_Result { snapshot, unavailable, retry, notSet }

class RoomLatestVisibleResult extends $pb.GeneratedMessage {
  factory RoomLatestVisibleResult({
    $core.List<$core.int>? roomId,
    RoomLatestVisibleSnapshot? snapshot,
    RoomSyncStateUnavailable? unavailable,
    RoomSyncStateRetry? retry,
  }) {
    final result = RoomLatestVisibleResult._();
    if (roomId != null) result.roomId = roomId;
    if (snapshot != null) result.snapshot = snapshot;
    if (unavailable != null) result.unavailable = unavailable;
    if (retry != null) result.retry = retry;
    return result;
  }

  RoomLatestVisibleResult._();

  factory RoomLatestVisibleResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleResult()..mergeFromBuffer(data, registry);
  factory RoomLatestVisibleResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleResult()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RoomLatestVisibleResult_Result>
      _RoomLatestVisibleResult_ResultByTag = {
    2: RoomLatestVisibleResult_Result.snapshot,
    3: RoomLatestVisibleResult_Result.unavailable,
    4: RoomLatestVisibleResult_Result.retry,
    0: RoomLatestVisibleResult_Result.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomLatestVisibleResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomLatestVisibleResult.$_createMessage)
    ..oo(0, [2, 3, 4])
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aOM<RoomLatestVisibleSnapshot>(2, _omitFieldNames ? '' : 'snapshot',
        subBuilder: RoomLatestVisibleSnapshot.$_createMessage)
    ..aOM<RoomSyncStateUnavailable>(3, _omitFieldNames ? '' : 'unavailable',
        subBuilder: RoomSyncStateUnavailable.$_createMessage)
    ..aOM<RoomSyncStateRetry>(4, _omitFieldNames ? '' : 'retry',
        subBuilder: RoomSyncStateRetry.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleResult copyWith(
          void Function(RoomLatestVisibleResult) updates) =>
      super.copyWith((message) => updates(message as RoomLatestVisibleResult))
          as RoomLatestVisibleResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomLatestVisibleResult() / RoomLatestVisibleResult.new instead')
  static RoomLatestVisibleResult create() => RoomLatestVisibleResult._();
  static $pb.GeneratedMessage $_createMessage() => RoomLatestVisibleResult._();
  @$core.override
  RoomLatestVisibleResult createEmptyInstance() => RoomLatestVisibleResult._();
  @$core.pragma('dart2js:noInline')
  static RoomLatestVisibleResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomLatestVisibleResult>(
          RoomLatestVisibleResult.$_createMessage);
  static RoomLatestVisibleResult? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  RoomLatestVisibleResult_Result whichResult() =>
      _RoomLatestVisibleResult_ResultByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  void clearResult() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.List<$core.int> get roomId => $_getN(0);
  @$pb.TagNumber(1)
  set roomId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  RoomLatestVisibleSnapshot get snapshot => $_getN(1);
  @$pb.TagNumber(2)
  set snapshot(RoomLatestVisibleSnapshot value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSnapshot() => $_has(1);
  @$pb.TagNumber(2)
  void clearSnapshot() => $_clearField(2);
  @$pb.TagNumber(2)
  RoomLatestVisibleSnapshot ensureSnapshot() => $_ensure(1);

  @$pb.TagNumber(3)
  RoomSyncStateUnavailable get unavailable => $_getN(2);
  @$pb.TagNumber(3)
  set unavailable(RoomSyncStateUnavailable value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasUnavailable() => $_has(2);
  @$pb.TagNumber(3)
  void clearUnavailable() => $_clearField(3);
  @$pb.TagNumber(3)
  RoomSyncStateUnavailable ensureUnavailable() => $_ensure(2);

  @$pb.TagNumber(4)
  RoomSyncStateRetry get retry => $_getN(3);
  @$pb.TagNumber(4)
  set retry(RoomSyncStateRetry value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasRetry() => $_has(3);
  @$pb.TagNumber(4)
  void clearRetry() => $_clearField(4);
  @$pb.TagNumber(4)
  RoomSyncStateRetry ensureRetry() => $_ensure(3);
}

class RoomLatestVisibleBatchResult extends $pb.GeneratedMessage {
  factory RoomLatestVisibleBatchResult({
    $core.Iterable<RoomLatestVisibleResult>? rooms,
  }) {
    final result = RoomLatestVisibleBatchResult._();
    if (rooms != null) result.rooms.addAll(rooms);
    return result;
  }

  RoomLatestVisibleBatchResult._();

  factory RoomLatestVisibleBatchResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleBatchResult()..mergeFromBuffer(data, registry);
  factory RoomLatestVisibleBatchResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomLatestVisibleBatchResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomLatestVisibleBatchResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RoomLatestVisibleBatchResult.$_createMessage)
    ..pPM<RoomLatestVisibleResult>(1, _omitFieldNames ? '' : 'rooms',
        subBuilder: RoomLatestVisibleResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleBatchResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomLatestVisibleBatchResult copyWith(
          void Function(RoomLatestVisibleBatchResult) updates) =>
      super.copyWith(
              (message) => updates(message as RoomLatestVisibleBatchResult))
          as RoomLatestVisibleBatchResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RoomLatestVisibleBatchResult() / RoomLatestVisibleBatchResult.new instead')
  static RoomLatestVisibleBatchResult create() =>
      RoomLatestVisibleBatchResult._();
  static $pb.GeneratedMessage $_createMessage() =>
      RoomLatestVisibleBatchResult._();
  @$core.override
  RoomLatestVisibleBatchResult createEmptyInstance() =>
      RoomLatestVisibleBatchResult._();
  @$core.pragma('dart2js:noInline')
  static RoomLatestVisibleBatchResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomLatestVisibleBatchResult>(
          RoomLatestVisibleBatchResult.$_createMessage);
  static RoomLatestVisibleBatchResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<RoomLatestVisibleResult> get rooms => $_getList(0);
}

class PresencePublicationControl extends $pb.GeneratedMessage {
  factory PresencePublicationControl({
    PresencePublicationControl_Mode? mode,
  }) {
    final result = PresencePublicationControl._();
    if (mode != null) result.mode = mode;
    return result;
  }

  PresencePublicationControl._();

  factory PresencePublicationControl.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresencePublicationControl()..mergeFromBuffer(data, registry);
  factory PresencePublicationControl.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresencePublicationControl()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresencePublicationControl',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresencePublicationControl.$_createMessage)
    ..aE<PresencePublicationControl_Mode>(1, _omitFieldNames ? '' : 'mode',
        enumValues: PresencePublicationControl_Mode.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresencePublicationControl clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresencePublicationControl copyWith(
          void Function(PresencePublicationControl) updates) =>
      super.copyWith(
              (message) => updates(message as PresencePublicationControl))
          as PresencePublicationControl;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PresencePublicationControl() / PresencePublicationControl.new instead')
  static PresencePublicationControl create() => PresencePublicationControl._();
  static $pb.GeneratedMessage $_createMessage() =>
      PresencePublicationControl._();
  @$core.override
  PresencePublicationControl createEmptyInstance() =>
      PresencePublicationControl._();
  @$core.pragma('dart2js:noInline')
  static PresencePublicationControl getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresencePublicationControl>(
          PresencePublicationControl.$_createMessage);
  static PresencePublicationControl? _defaultInstance;

  @$pb.TagNumber(1)
  PresencePublicationControl_Mode get mode => $_getN(0);
  @$pb.TagNumber(1)
  set mode(PresencePublicationControl_Mode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMode() => $_has(0);
  @$pb.TagNumber(1)
  void clearMode() => $_clearField(1);
}

class PresencePublicationControlled extends $pb.GeneratedMessage {
  factory PresencePublicationControlled({
    PresencePublicationControl_Mode? mode,
  }) {
    final result = PresencePublicationControlled._();
    if (mode != null) result.mode = mode;
    return result;
  }

  PresencePublicationControlled._();

  factory PresencePublicationControlled.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresencePublicationControlled()..mergeFromBuffer(data, registry);
  factory PresencePublicationControlled.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresencePublicationControlled()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresencePublicationControlled',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: PresencePublicationControlled.$_createMessage)
    ..aE<PresencePublicationControl_Mode>(1, _omitFieldNames ? '' : 'mode',
        enumValues: PresencePublicationControl_Mode.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresencePublicationControlled clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresencePublicationControlled copyWith(
          void Function(PresencePublicationControlled) updates) =>
      super.copyWith(
              (message) => updates(message as PresencePublicationControlled))
          as PresencePublicationControlled;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PresencePublicationControlled() / PresencePublicationControlled.new instead')
  static PresencePublicationControlled create() =>
      PresencePublicationControlled._();
  static $pb.GeneratedMessage $_createMessage() =>
      PresencePublicationControlled._();
  @$core.override
  PresencePublicationControlled createEmptyInstance() =>
      PresencePublicationControlled._();
  @$core.pragma('dart2js:noInline')
  static PresencePublicationControlled getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresencePublicationControlled>(
          PresencePublicationControlled.$_createMessage);
  static PresencePublicationControlled? _defaultInstance;

  @$pb.TagNumber(1)
  PresencePublicationControl_Mode get mode => $_getN(0);
  @$pb.TagNumber(1)
  set mode(PresencePublicationControl_Mode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMode() => $_has(0);
  @$pb.TagNumber(1)
  void clearMode() => $_clearField(1);
}

class RealtimeCoverage extends $pb.GeneratedMessage {
  factory RealtimeCoverage({
    RealtimeCoverage_Scope? scope,
    $core.List<$core.int>? scopeId,
    $fixnum.Int64? revision,
    RealtimeCoverage_State? state,
    RealtimeCoverage_Reason? reason,
    $fixnum.Int64? scopeGeneration,
    $fixnum.Int64? highWatermark,
    $core.List<$core.int>? connectionEpoch,
  }) {
    final result = RealtimeCoverage._();
    if (scope != null) result.scope = scope;
    if (scopeId != null) result.scopeId = scopeId;
    if (revision != null) result.revision = revision;
    if (state != null) result.state = state;
    if (reason != null) result.reason = reason;
    if (scopeGeneration != null) result.scopeGeneration = scopeGeneration;
    if (highWatermark != null) result.highWatermark = highWatermark;
    if (connectionEpoch != null) result.connectionEpoch = connectionEpoch;
    return result;
  }

  RealtimeCoverage._();

  factory RealtimeCoverage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RealtimeCoverage()..mergeFromBuffer(data, registry);
  factory RealtimeCoverage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RealtimeCoverage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RealtimeCoverage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: RealtimeCoverage.$_createMessage)
    ..aE<RealtimeCoverage_Scope>(1, _omitFieldNames ? '' : 'scope',
        enumValues: RealtimeCoverage_Scope.values)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'scopeId', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'revision', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aE<RealtimeCoverage_State>(4, _omitFieldNames ? '' : 'state',
        enumValues: RealtimeCoverage_State.values)
    ..aE<RealtimeCoverage_Reason>(5, _omitFieldNames ? '' : 'reason',
        enumValues: RealtimeCoverage_Reason.values)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'scopeGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        7, _omitFieldNames ? '' : 'highWatermark', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        8, _omitFieldNames ? '' : 'connectionEpoch', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RealtimeCoverage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RealtimeCoverage copyWith(void Function(RealtimeCoverage) updates) =>
      super.copyWith((message) => updates(message as RealtimeCoverage))
          as RealtimeCoverage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RealtimeCoverage() / RealtimeCoverage.new instead')
  static RealtimeCoverage create() => RealtimeCoverage._();
  static $pb.GeneratedMessage $_createMessage() => RealtimeCoverage._();
  @$core.override
  RealtimeCoverage createEmptyInstance() => RealtimeCoverage._();
  @$core.pragma('dart2js:noInline')
  static RealtimeCoverage getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RealtimeCoverage>(
          RealtimeCoverage.$_createMessage);
  static RealtimeCoverage? _defaultInstance;

  @$pb.TagNumber(1)
  RealtimeCoverage_Scope get scope => $_getN(0);
  @$pb.TagNumber(1)
  set scope(RealtimeCoverage_Scope value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasScope() => $_has(0);
  @$pb.TagNumber(1)
  void clearScope() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get scopeId => $_getN(1);
  @$pb.TagNumber(2)
  set scopeId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasScopeId() => $_has(1);
  @$pb.TagNumber(2)
  void clearScopeId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get revision => $_getI64(2);
  @$pb.TagNumber(3)
  set revision($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearRevision() => $_clearField(3);

  @$pb.TagNumber(4)
  RealtimeCoverage_State get state => $_getN(3);
  @$pb.TagNumber(4)
  set state(RealtimeCoverage_State value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasState() => $_has(3);
  @$pb.TagNumber(4)
  void clearState() => $_clearField(4);

  @$pb.TagNumber(5)
  RealtimeCoverage_Reason get reason => $_getN(4);
  @$pb.TagNumber(5)
  set reason(RealtimeCoverage_Reason value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasReason() => $_has(4);
  @$pb.TagNumber(5)
  void clearReason() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get scopeGeneration => $_getI64(5);
  @$pb.TagNumber(6)
  set scopeGeneration($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasScopeGeneration() => $_has(5);
  @$pb.TagNumber(6)
  void clearScopeGeneration() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get highWatermark => $_getI64(6);
  @$pb.TagNumber(7)
  set highWatermark($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasHighWatermark() => $_has(6);
  @$pb.TagNumber(7)
  void clearHighWatermark() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.List<$core.int> get connectionEpoch => $_getN(7);
  @$pb.TagNumber(8)
  set connectionEpoch($core.List<$core.int> value) => $_setBytes(7, value);
  @$pb.TagNumber(8)
  $core.bool hasConnectionEpoch() => $_has(7);
  @$pb.TagNumber(8)
  void clearConnectionEpoch() => $_clearField(8);
}

class CallIceServer extends $pb.GeneratedMessage {
  factory CallIceServer({
    $core.Iterable<$core.String>? urls,
    $core.String? username,
    $core.String? credential,
  }) {
    final result = CallIceServer._();
    if (urls != null) result.urls.addAll(urls);
    if (username != null) result.username = username;
    if (credential != null) result.credential = credential;
    return result;
  }

  CallIceServer._();

  factory CallIceServer.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallIceServer()..mergeFromBuffer(data, registry);
  factory CallIceServer.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallIceServer()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallIceServer',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallIceServer.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'urls')
    ..aOS(2, _omitFieldNames ? '' : 'username')
    ..aOS(3, _omitFieldNames ? '' : 'credential')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallIceServer clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallIceServer copyWith(void Function(CallIceServer) updates) =>
      super.copyWith((message) => updates(message as CallIceServer))
          as CallIceServer;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallIceServer() / CallIceServer.new instead')
  static CallIceServer create() => CallIceServer._();
  static $pb.GeneratedMessage $_createMessage() => CallIceServer._();
  @$core.override
  CallIceServer createEmptyInstance() => CallIceServer._();
  @$core.pragma('dart2js:noInline')
  static CallIceServer getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallIceServer>(
          CallIceServer.$_createMessage);
  static CallIceServer? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get urls => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get username => $_getSZ(1);
  @$pb.TagNumber(2)
  set username($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUsername() => $_has(1);
  @$pb.TagNumber(2)
  void clearUsername() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get credential => $_getSZ(2);
  @$pb.TagNumber(3)
  set credential($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCredential() => $_has(2);
  @$pb.TagNumber(3)
  void clearCredential() => $_clearField(3);
}

/// Short-lived media room grant issued only after accept / glare merge / renew.
class CallMediaGrant extends $pb.GeneratedMessage {
  factory CallMediaGrant({
    $core.String? signalingUrl,
    $core.String? accessToken,
    $fixnum.Int64? expiresAtMs,
    $core.Iterable<CallIceServer>? iceServers,
  }) {
    final result = CallMediaGrant._();
    if (signalingUrl != null) result.signalingUrl = signalingUrl;
    if (accessToken != null) result.accessToken = accessToken;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    if (iceServers != null) result.iceServers.addAll(iceServers);
    return result;
  }

  CallMediaGrant._();

  factory CallMediaGrant.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaGrant()..mergeFromBuffer(data, registry);
  factory CallMediaGrant.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaGrant()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaGrant',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaGrant.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'signalingUrl')
    ..aOS(2, _omitFieldNames ? '' : 'accessToken')
    ..aInt64(3, _omitFieldNames ? '' : 'expiresAtMs')
    ..pPM<CallIceServer>(4, _omitFieldNames ? '' : 'iceServers',
        subBuilder: CallIceServer.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaGrant clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaGrant copyWith(void Function(CallMediaGrant) updates) =>
      super.copyWith((message) => updates(message as CallMediaGrant))
          as CallMediaGrant;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallMediaGrant() / CallMediaGrant.new instead')
  static CallMediaGrant create() => CallMediaGrant._();
  static $pb.GeneratedMessage $_createMessage() => CallMediaGrant._();
  @$core.override
  CallMediaGrant createEmptyInstance() => CallMediaGrant._();
  @$core.pragma('dart2js:noInline')
  static CallMediaGrant getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallMediaGrant>(
          CallMediaGrant.$_createMessage);
  static CallMediaGrant? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get signalingUrl => $_getSZ(0);
  @$pb.TagNumber(1)
  set signalingUrl($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSignalingUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearSignalingUrl() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get accessToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set accessToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAccessToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearAccessToken() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get expiresAtMs => $_getI64(2);
  @$pb.TagNumber(3)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpiresAtMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpiresAtMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<CallIceServer> get iceServers => $_getList(3);
}

/// Immutable structured call record persisted as a room message body.
class CallRecord extends $pb.GeneratedMessage {
  factory CallRecord({
    $core.List<$core.int>? callId,
    CallKind? initialKind,
    CallKind? finalKind,
    CallEndReason? endReason,
    $fixnum.Int64? durationMs,
    $core.List<$core.int>? callerUserId,
  }) {
    final result = CallRecord._();
    if (callId != null) result.callId = callId;
    if (initialKind != null) result.initialKind = initialKind;
    if (finalKind != null) result.finalKind = finalKind;
    if (endReason != null) result.endReason = endReason;
    if (durationMs != null) result.durationMs = durationMs;
    if (callerUserId != null) result.callerUserId = callerUserId;
    return result;
  }

  CallRecord._();

  factory CallRecord.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallRecord()..mergeFromBuffer(data, registry);
  factory CallRecord.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallRecord()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallRecord',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallRecord.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..aE<CallKind>(2, _omitFieldNames ? '' : 'initialKind',
        enumValues: CallKind.values)
    ..aE<CallKind>(3, _omitFieldNames ? '' : 'finalKind',
        enumValues: CallKind.values)
    ..aE<CallEndReason>(4, _omitFieldNames ? '' : 'endReason',
        enumValues: CallEndReason.values)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'durationMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'callerUserId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallRecord clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallRecord copyWith(void Function(CallRecord) updates) =>
      super.copyWith((message) => updates(message as CallRecord)) as CallRecord;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallRecord() / CallRecord.new instead')
  static CallRecord create() => CallRecord._();
  static $pb.GeneratedMessage $_createMessage() => CallRecord._();
  @$core.override
  CallRecord createEmptyInstance() => CallRecord._();
  @$core.pragma('dart2js:noInline')
  static CallRecord getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallRecord>(CallRecord.$_createMessage);
  static CallRecord? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  CallKind get initialKind => $_getN(1);
  @$pb.TagNumber(2)
  set initialKind(CallKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasInitialKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearInitialKind() => $_clearField(2);

  @$pb.TagNumber(3)
  CallKind get finalKind => $_getN(2);
  @$pb.TagNumber(3)
  set finalKind(CallKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasFinalKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearFinalKind() => $_clearField(3);

  @$pb.TagNumber(4)
  CallEndReason get endReason => $_getN(3);
  @$pb.TagNumber(4)
  set endReason(CallEndReason value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasEndReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearEndReason() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get durationMs => $_getI64(4);
  @$pb.TagNumber(5)
  set durationMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDurationMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearDurationMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.List<$core.int> get callerUserId => $_getN(5);
  @$pb.TagNumber(6)
  set callerUserId($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCallerUserId() => $_has(5);
  @$pb.TagNumber(6)
  void clearCallerUserId() => $_clearField(6);
}

class CallParticipantSnapshot extends $pb.GeneratedMessage {
  factory CallParticipantSnapshot({
    $core.List<$core.int>? userId,
    CallParticipantRole? role,
    CallParticipantState? state,
    $core.List<$core.int>? activeDeviceId,
  }) {
    final result = CallParticipantSnapshot._();
    if (userId != null) result.userId = userId;
    if (role != null) result.role = role;
    if (state != null) result.state = state;
    if (activeDeviceId != null) result.activeDeviceId = activeDeviceId;
    return result;
  }

  CallParticipantSnapshot._();

  factory CallParticipantSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallParticipantSnapshot()..mergeFromBuffer(data, registry);
  factory CallParticipantSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallParticipantSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallParticipantSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallParticipantSnapshot.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'userId', $pb.PbFieldType.OY)
    ..aE<CallParticipantRole>(2, _omitFieldNames ? '' : 'role',
        enumValues: CallParticipantRole.values)
    ..aE<CallParticipantState>(3, _omitFieldNames ? '' : 'state',
        enumValues: CallParticipantState.values)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'activeDeviceId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallParticipantSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallParticipantSnapshot copyWith(
          void Function(CallParticipantSnapshot) updates) =>
      super.copyWith((message) => updates(message as CallParticipantSnapshot))
          as CallParticipantSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CallParticipantSnapshot() / CallParticipantSnapshot.new instead')
  static CallParticipantSnapshot create() => CallParticipantSnapshot._();
  static $pb.GeneratedMessage $_createMessage() => CallParticipantSnapshot._();
  @$core.override
  CallParticipantSnapshot createEmptyInstance() => CallParticipantSnapshot._();
  @$core.pragma('dart2js:noInline')
  static CallParticipantSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallParticipantSnapshot>(
          CallParticipantSnapshot.$_createMessage);
  static CallParticipantSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get userId => $_getN(0);
  @$pb.TagNumber(1)
  set userId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  CallParticipantRole get role => $_getN(1);
  @$pb.TagNumber(2)
  set role(CallParticipantRole value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearRole() => $_clearField(2);

  @$pb.TagNumber(3)
  CallParticipantState get state => $_getN(2);
  @$pb.TagNumber(3)
  set state(CallParticipantState value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasState() => $_has(2);
  @$pb.TagNumber(3)
  void clearState() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get activeDeviceId => $_getN(3);
  @$pb.TagNumber(4)
  set activeDeviceId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasActiveDeviceId() => $_has(3);
  @$pb.TagNumber(4)
  void clearActiveDeviceId() => $_clearField(4);
}

class CallSessionSnapshot extends $pb.GeneratedMessage {
  factory CallSessionSnapshot({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? roomId,
    CallTopology? topology,
    $core.List<$core.int>? callerUserId,
    CallKind? initialKind,
    CallKind? currentKind,
    CallState? state,
    $fixnum.Int64? ringDeadlineMs,
    $fixnum.Int64? connectedAtMs,
    $core.Iterable<CallParticipantSnapshot>? participants,
  }) {
    final result = CallSessionSnapshot._();
    if (callId != null) result.callId = callId;
    if (roomId != null) result.roomId = roomId;
    if (topology != null) result.topology = topology;
    if (callerUserId != null) result.callerUserId = callerUserId;
    if (initialKind != null) result.initialKind = initialKind;
    if (currentKind != null) result.currentKind = currentKind;
    if (state != null) result.state = state;
    if (ringDeadlineMs != null) result.ringDeadlineMs = ringDeadlineMs;
    if (connectedAtMs != null) result.connectedAtMs = connectedAtMs;
    if (participants != null) result.participants.addAll(participants);
    return result;
  }

  CallSessionSnapshot._();

  factory CallSessionSnapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallSessionSnapshot()..mergeFromBuffer(data, registry);
  factory CallSessionSnapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallSessionSnapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallSessionSnapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallSessionSnapshot.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallTopology>(3, _omitFieldNames ? '' : 'topology',
        enumValues: CallTopology.values)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'callerUserId', $pb.PbFieldType.OY)
    ..aE<CallKind>(5, _omitFieldNames ? '' : 'initialKind',
        enumValues: CallKind.values)
    ..aE<CallKind>(6, _omitFieldNames ? '' : 'currentKind',
        enumValues: CallKind.values)
    ..aE<CallState>(7, _omitFieldNames ? '' : 'state',
        enumValues: CallState.values)
    ..aInt64(8, _omitFieldNames ? '' : 'ringDeadlineMs')
    ..aInt64(9, _omitFieldNames ? '' : 'connectedAtMs')
    ..pPM<CallParticipantSnapshot>(10, _omitFieldNames ? '' : 'participants',
        subBuilder: CallParticipantSnapshot.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallSessionSnapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallSessionSnapshot copyWith(void Function(CallSessionSnapshot) updates) =>
      super.copyWith((message) => updates(message as CallSessionSnapshot))
          as CallSessionSnapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use CallSessionSnapshot() / CallSessionSnapshot.new instead')
  static CallSessionSnapshot create() => CallSessionSnapshot._();
  static $pb.GeneratedMessage $_createMessage() => CallSessionSnapshot._();
  @$core.override
  CallSessionSnapshot createEmptyInstance() => CallSessionSnapshot._();
  @$core.pragma('dart2js:noInline')
  static CallSessionSnapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallSessionSnapshot>(
          CallSessionSnapshot.$_createMessage);
  static CallSessionSnapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallTopology get topology => $_getN(2);
  @$pb.TagNumber(3)
  set topology(CallTopology value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasTopology() => $_has(2);
  @$pb.TagNumber(3)
  void clearTopology() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get callerUserId => $_getN(3);
  @$pb.TagNumber(4)
  set callerUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCallerUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearCallerUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  CallKind get initialKind => $_getN(4);
  @$pb.TagNumber(5)
  set initialKind(CallKind value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasInitialKind() => $_has(4);
  @$pb.TagNumber(5)
  void clearInitialKind() => $_clearField(5);

  @$pb.TagNumber(6)
  CallKind get currentKind => $_getN(5);
  @$pb.TagNumber(6)
  set currentKind(CallKind value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCurrentKind() => $_has(5);
  @$pb.TagNumber(6)
  void clearCurrentKind() => $_clearField(6);

  @$pb.TagNumber(7)
  CallState get state => $_getN(6);
  @$pb.TagNumber(7)
  set state(CallState value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasState() => $_has(6);
  @$pb.TagNumber(7)
  void clearState() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get ringDeadlineMs => $_getI64(7);
  @$pb.TagNumber(8)
  set ringDeadlineMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasRingDeadlineMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearRingDeadlineMs() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get connectedAtMs => $_getI64(8);
  @$pb.TagNumber(9)
  set connectedAtMs($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasConnectedAtMs() => $_has(8);
  @$pb.TagNumber(9)
  void clearConnectedAtMs() => $_clearField(9);

  @$pb.TagNumber(10)
  $pb.PbList<CallParticipantSnapshot> get participants => $_getList(9);
}

class CallCreate extends $pb.GeneratedMessage {
  factory CallCreate({
    $core.List<$core.int>? clientCallId,
    $core.List<$core.int>? roomId,
    CallKind? kind,
  }) {
    final result = CallCreate._();
    if (clientCallId != null) result.clientCallId = clientCallId;
    if (roomId != null) result.roomId = roomId;
    if (kind != null) result.kind = kind;
    return result;
  }

  CallCreate._();

  factory CallCreate.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallCreate()..mergeFromBuffer(data, registry);
  factory CallCreate.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallCreate()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallCreate',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallCreate.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'clientCallId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: CallKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallCreate clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallCreate copyWith(void Function(CallCreate) updates) =>
      super.copyWith((message) => updates(message as CallCreate)) as CallCreate;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallCreate() / CallCreate.new instead')
  static CallCreate create() => CallCreate._();
  static $pb.GeneratedMessage $_createMessage() => CallCreate._();
  @$core.override
  CallCreate createEmptyInstance() => CallCreate._();
  @$core.pragma('dart2js:noInline')
  static CallCreate getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallCreate>(CallCreate.$_createMessage);
  static CallCreate? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get clientCallId => $_getN(0);
  @$pb.TagNumber(1)
  set clientCallId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasClientCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearClientCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(CallKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);
}

class CallCreated extends $pb.GeneratedMessage {
  factory CallCreated({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? roomId,
    CallTopology? topology,
    CallKind? kind,
    CallState? state,
    $fixnum.Int64? ringDeadlineMs,
    $core.bool? mergedFromGlare,
    CallMediaGrant? mediaGrant,
    $core.List<$core.int>? peerUserId,
  }) {
    final result = CallCreated._();
    if (callId != null) result.callId = callId;
    if (roomId != null) result.roomId = roomId;
    if (topology != null) result.topology = topology;
    if (kind != null) result.kind = kind;
    if (state != null) result.state = state;
    if (ringDeadlineMs != null) result.ringDeadlineMs = ringDeadlineMs;
    if (mergedFromGlare != null) result.mergedFromGlare = mergedFromGlare;
    if (mediaGrant != null) result.mediaGrant = mediaGrant;
    if (peerUserId != null) result.peerUserId = peerUserId;
    return result;
  }

  CallCreated._();

  factory CallCreated.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallCreated()..mergeFromBuffer(data, registry);
  factory CallCreated.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallCreated()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallCreated',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallCreated.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallTopology>(3, _omitFieldNames ? '' : 'topology',
        enumValues: CallTopology.values)
    ..aE<CallKind>(4, _omitFieldNames ? '' : 'kind',
        enumValues: CallKind.values)
    ..aE<CallState>(5, _omitFieldNames ? '' : 'state',
        enumValues: CallState.values)
    ..aInt64(6, _omitFieldNames ? '' : 'ringDeadlineMs')
    ..aOB(7, _omitFieldNames ? '' : 'mergedFromGlare')
    ..aOM<CallMediaGrant>(8, _omitFieldNames ? '' : 'mediaGrant',
        subBuilder: CallMediaGrant.$_createMessage)
    ..a<$core.List<$core.int>>(
        9, _omitFieldNames ? '' : 'peerUserId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallCreated clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallCreated copyWith(void Function(CallCreated) updates) =>
      super.copyWith((message) => updates(message as CallCreated))
          as CallCreated;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallCreated() / CallCreated.new instead')
  static CallCreated create() => CallCreated._();
  static $pb.GeneratedMessage $_createMessage() => CallCreated._();
  @$core.override
  CallCreated createEmptyInstance() => CallCreated._();
  @$core.pragma('dart2js:noInline')
  static CallCreated getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallCreated>(
          CallCreated.$_createMessage);
  static CallCreated? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallTopology get topology => $_getN(2);
  @$pb.TagNumber(3)
  set topology(CallTopology value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasTopology() => $_has(2);
  @$pb.TagNumber(3)
  void clearTopology() => $_clearField(3);

  @$pb.TagNumber(4)
  CallKind get kind => $_getN(3);
  @$pb.TagNumber(4)
  set kind(CallKind value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasKind() => $_has(3);
  @$pb.TagNumber(4)
  void clearKind() => $_clearField(4);

  @$pb.TagNumber(5)
  CallState get state => $_getN(4);
  @$pb.TagNumber(5)
  set state(CallState value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasState() => $_has(4);
  @$pb.TagNumber(5)
  void clearState() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get ringDeadlineMs => $_getI64(5);
  @$pb.TagNumber(6)
  set ringDeadlineMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRingDeadlineMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearRingDeadlineMs() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get mergedFromGlare => $_getBF(6);
  @$pb.TagNumber(7)
  set mergedFromGlare($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMergedFromGlare() => $_has(6);
  @$pb.TagNumber(7)
  void clearMergedFromGlare() => $_clearField(7);

  @$pb.TagNumber(8)
  CallMediaGrant get mediaGrant => $_getN(7);
  @$pb.TagNumber(8)
  set mediaGrant(CallMediaGrant value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasMediaGrant() => $_has(7);
  @$pb.TagNumber(8)
  void clearMediaGrant() => $_clearField(8);
  @$pb.TagNumber(8)
  CallMediaGrant ensureMediaGrant() => $_ensure(7);

  @$pb.TagNumber(9)
  $core.List<$core.int> get peerUserId => $_getN(8);
  @$pb.TagNumber(9)
  set peerUserId($core.List<$core.int> value) => $_setBytes(8, value);
  @$pb.TagNumber(9)
  $core.bool hasPeerUserId() => $_has(8);
  @$pb.TagNumber(9)
  void clearPeerUserId() => $_clearField(9);
}

class CallIncoming extends $pb.GeneratedMessage {
  factory CallIncoming({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? roomId,
    CallTopology? topology,
    $core.List<$core.int>? callerUserId,
    CallKind? kind,
    $fixnum.Int64? ringDeadlineMs,
    $fixnum.Int64? serverCreatedAtMs,
  }) {
    final result = CallIncoming._();
    if (callId != null) result.callId = callId;
    if (roomId != null) result.roomId = roomId;
    if (topology != null) result.topology = topology;
    if (callerUserId != null) result.callerUserId = callerUserId;
    if (kind != null) result.kind = kind;
    if (ringDeadlineMs != null) result.ringDeadlineMs = ringDeadlineMs;
    if (serverCreatedAtMs != null) result.serverCreatedAtMs = serverCreatedAtMs;
    return result;
  }

  CallIncoming._();

  factory CallIncoming.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallIncoming()..mergeFromBuffer(data, registry);
  factory CallIncoming.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallIncoming()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallIncoming',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallIncoming.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallTopology>(3, _omitFieldNames ? '' : 'topology',
        enumValues: CallTopology.values)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'callerUserId', $pb.PbFieldType.OY)
    ..aE<CallKind>(5, _omitFieldNames ? '' : 'kind',
        enumValues: CallKind.values)
    ..aInt64(6, _omitFieldNames ? '' : 'ringDeadlineMs')
    ..aInt64(7, _omitFieldNames ? '' : 'serverCreatedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallIncoming clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallIncoming copyWith(void Function(CallIncoming) updates) =>
      super.copyWith((message) => updates(message as CallIncoming))
          as CallIncoming;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallIncoming() / CallIncoming.new instead')
  static CallIncoming create() => CallIncoming._();
  static $pb.GeneratedMessage $_createMessage() => CallIncoming._();
  @$core.override
  CallIncoming createEmptyInstance() => CallIncoming._();
  @$core.pragma('dart2js:noInline')
  static CallIncoming getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallIncoming>(
          CallIncoming.$_createMessage);
  static CallIncoming? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallTopology get topology => $_getN(2);
  @$pb.TagNumber(3)
  set topology(CallTopology value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasTopology() => $_has(2);
  @$pb.TagNumber(3)
  void clearTopology() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get callerUserId => $_getN(3);
  @$pb.TagNumber(4)
  set callerUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCallerUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearCallerUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  CallKind get kind => $_getN(4);
  @$pb.TagNumber(5)
  set kind(CallKind value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasKind() => $_has(4);
  @$pb.TagNumber(5)
  void clearKind() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get ringDeadlineMs => $_getI64(5);
  @$pb.TagNumber(6)
  set ringDeadlineMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRingDeadlineMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearRingDeadlineMs() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get serverCreatedAtMs => $_getI64(6);
  @$pb.TagNumber(7)
  set serverCreatedAtMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasServerCreatedAtMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearServerCreatedAtMs() => $_clearField(7);
}

class CallAccept extends $pb.GeneratedMessage {
  factory CallAccept({
    $core.List<$core.int>? callId,
  }) {
    final result = CallAccept._();
    if (callId != null) result.callId = callId;
    return result;
  }

  CallAccept._();

  factory CallAccept.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallAccept()..mergeFromBuffer(data, registry);
  factory CallAccept.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallAccept()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallAccept',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallAccept.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallAccept clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallAccept copyWith(void Function(CallAccept) updates) =>
      super.copyWith((message) => updates(message as CallAccept)) as CallAccept;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallAccept() / CallAccept.new instead')
  static CallAccept create() => CallAccept._();
  static $pb.GeneratedMessage $_createMessage() => CallAccept._();
  @$core.override
  CallAccept createEmptyInstance() => CallAccept._();
  @$core.pragma('dart2js:noInline')
  static CallAccept getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallAccept>(CallAccept.$_createMessage);
  static CallAccept? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);
}

class CallAccepted extends $pb.GeneratedMessage {
  factory CallAccepted({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? roomId,
    CallKind? kind,
    $core.List<$core.int>? acceptedByUserId,
    $core.List<$core.int>? acceptedDeviceId,
    CallMediaGrant? mediaGrant,
  }) {
    final result = CallAccepted._();
    if (callId != null) result.callId = callId;
    if (roomId != null) result.roomId = roomId;
    if (kind != null) result.kind = kind;
    if (acceptedByUserId != null) result.acceptedByUserId = acceptedByUserId;
    if (acceptedDeviceId != null) result.acceptedDeviceId = acceptedDeviceId;
    if (mediaGrant != null) result.mediaGrant = mediaGrant;
    return result;
  }

  CallAccepted._();

  factory CallAccepted.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallAccepted()..mergeFromBuffer(data, registry);
  factory CallAccepted.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallAccepted()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallAccepted',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallAccepted.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: CallKind.values)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'acceptedByUserId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'acceptedDeviceId', $pb.PbFieldType.OY)
    ..aOM<CallMediaGrant>(6, _omitFieldNames ? '' : 'mediaGrant',
        subBuilder: CallMediaGrant.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallAccepted clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallAccepted copyWith(void Function(CallAccepted) updates) =>
      super.copyWith((message) => updates(message as CallAccepted))
          as CallAccepted;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallAccepted() / CallAccepted.new instead')
  static CallAccepted create() => CallAccepted._();
  static $pb.GeneratedMessage $_createMessage() => CallAccepted._();
  @$core.override
  CallAccepted createEmptyInstance() => CallAccepted._();
  @$core.pragma('dart2js:noInline')
  static CallAccepted getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallAccepted>(
          CallAccepted.$_createMessage);
  static CallAccepted? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(CallKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get acceptedByUserId => $_getN(3);
  @$pb.TagNumber(4)
  set acceptedByUserId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAcceptedByUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearAcceptedByUserId() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get acceptedDeviceId => $_getN(4);
  @$pb.TagNumber(5)
  set acceptedDeviceId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAcceptedDeviceId() => $_has(4);
  @$pb.TagNumber(5)
  void clearAcceptedDeviceId() => $_clearField(5);

  @$pb.TagNumber(6)
  CallMediaGrant get mediaGrant => $_getN(5);
  @$pb.TagNumber(6)
  set mediaGrant(CallMediaGrant value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasMediaGrant() => $_has(5);
  @$pb.TagNumber(6)
  void clearMediaGrant() => $_clearField(6);
  @$pb.TagNumber(6)
  CallMediaGrant ensureMediaGrant() => $_ensure(5);
}

class CallReject extends $pb.GeneratedMessage {
  factory CallReject({
    $core.List<$core.int>? callId,
  }) {
    final result = CallReject._();
    if (callId != null) result.callId = callId;
    return result;
  }

  CallReject._();

  factory CallReject.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallReject()..mergeFromBuffer(data, registry);
  factory CallReject.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallReject()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallReject',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallReject.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallReject clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallReject copyWith(void Function(CallReject) updates) =>
      super.copyWith((message) => updates(message as CallReject)) as CallReject;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallReject() / CallReject.new instead')
  static CallReject create() => CallReject._();
  static $pb.GeneratedMessage $_createMessage() => CallReject._();
  @$core.override
  CallReject createEmptyInstance() => CallReject._();
  @$core.pragma('dart2js:noInline')
  static CallReject getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallReject>(CallReject.$_createMessage);
  static CallReject? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);
}

class CallCancel extends $pb.GeneratedMessage {
  factory CallCancel({
    $core.List<$core.int>? callId,
  }) {
    final result = CallCancel._();
    if (callId != null) result.callId = callId;
    return result;
  }

  CallCancel._();

  factory CallCancel.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallCancel()..mergeFromBuffer(data, registry);
  factory CallCancel.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallCancel()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallCancel',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallCancel.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallCancel clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallCancel copyWith(void Function(CallCancel) updates) =>
      super.copyWith((message) => updates(message as CallCancel)) as CallCancel;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallCancel() / CallCancel.new instead')
  static CallCancel create() => CallCancel._();
  static $pb.GeneratedMessage $_createMessage() => CallCancel._();
  @$core.override
  CallCancel createEmptyInstance() => CallCancel._();
  @$core.pragma('dart2js:noInline')
  static CallCancel getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallCancel>(CallCancel.$_createMessage);
  static CallCancel? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);
}

class CallHangup extends $pb.GeneratedMessage {
  factory CallHangup({
    $core.List<$core.int>? callId,
  }) {
    final result = CallHangup._();
    if (callId != null) result.callId = callId;
    return result;
  }

  CallHangup._();

  factory CallHangup.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallHangup()..mergeFromBuffer(data, registry);
  factory CallHangup.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallHangup()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallHangup',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallHangup.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallHangup clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallHangup copyWith(void Function(CallHangup) updates) =>
      super.copyWith((message) => updates(message as CallHangup)) as CallHangup;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallHangup() / CallHangup.new instead')
  static CallHangup create() => CallHangup._();
  static $pb.GeneratedMessage $_createMessage() => CallHangup._();
  @$core.override
  CallHangup createEmptyInstance() => CallHangup._();
  @$core.pragma('dart2js:noInline')
  static CallHangup getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallHangup>(CallHangup.$_createMessage);
  static CallHangup? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);
}

class CallEnded extends $pb.GeneratedMessage {
  factory CallEnded({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? roomId,
    CallEndReason? reason,
    $fixnum.Int64? durationMs,
    $core.List<$core.int>? endedByUserId,
    $fixnum.Int64? endedAtMs,
  }) {
    final result = CallEnded._();
    if (callId != null) result.callId = callId;
    if (roomId != null) result.roomId = roomId;
    if (reason != null) result.reason = reason;
    if (durationMs != null) result.durationMs = durationMs;
    if (endedByUserId != null) result.endedByUserId = endedByUserId;
    if (endedAtMs != null) result.endedAtMs = endedAtMs;
    return result;
  }

  CallEnded._();

  factory CallEnded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallEnded()..mergeFromBuffer(data, registry);
  factory CallEnded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallEnded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallEnded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallEnded.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallEndReason>(3, _omitFieldNames ? '' : 'reason',
        enumValues: CallEndReason.values)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'durationMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'endedByUserId', $pb.PbFieldType.OY)
    ..aInt64(6, _omitFieldNames ? '' : 'endedAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallEnded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallEnded copyWith(void Function(CallEnded) updates) =>
      super.copyWith((message) => updates(message as CallEnded)) as CallEnded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallEnded() / CallEnded.new instead')
  static CallEnded create() => CallEnded._();
  static $pb.GeneratedMessage $_createMessage() => CallEnded._();
  @$core.override
  CallEnded createEmptyInstance() => CallEnded._();
  @$core.pragma('dart2js:noInline')
  static CallEnded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallEnded>(CallEnded.$_createMessage);
  static CallEnded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallEndReason get reason => $_getN(2);
  @$pb.TagNumber(3)
  set reason(CallEndReason value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasReason() => $_has(2);
  @$pb.TagNumber(3)
  void clearReason() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get durationMs => $_getI64(3);
  @$pb.TagNumber(4)
  set durationMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDurationMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearDurationMs() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get endedByUserId => $_getN(4);
  @$pb.TagNumber(5)
  set endedByUserId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasEndedByUserId() => $_has(4);
  @$pb.TagNumber(5)
  void clearEndedByUserId() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get endedAtMs => $_getI64(5);
  @$pb.TagNumber(6)
  set endedAtMs($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasEndedAtMs() => $_has(5);
  @$pb.TagNumber(6)
  void clearEndedAtMs() => $_clearField(6);
}

class CallDismissed extends $pb.GeneratedMessage {
  factory CallDismissed({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? roomId,
    CallEndReason? reason,
    $core.List<$core.int>? handledByDeviceId,
  }) {
    final result = CallDismissed._();
    if (callId != null) result.callId = callId;
    if (roomId != null) result.roomId = roomId;
    if (reason != null) result.reason = reason;
    if (handledByDeviceId != null) result.handledByDeviceId = handledByDeviceId;
    return result;
  }

  CallDismissed._();

  factory CallDismissed.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallDismissed()..mergeFromBuffer(data, registry);
  factory CallDismissed.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallDismissed()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallDismissed',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallDismissed.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'roomId', $pb.PbFieldType.OY)
    ..aE<CallEndReason>(3, _omitFieldNames ? '' : 'reason',
        enumValues: CallEndReason.values)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'handledByDeviceId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallDismissed clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallDismissed copyWith(void Function(CallDismissed) updates) =>
      super.copyWith((message) => updates(message as CallDismissed))
          as CallDismissed;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallDismissed() / CallDismissed.new instead')
  static CallDismissed create() => CallDismissed._();
  static $pb.GeneratedMessage $_createMessage() => CallDismissed._();
  @$core.override
  CallDismissed createEmptyInstance() => CallDismissed._();
  @$core.pragma('dart2js:noInline')
  static CallDismissed getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallDismissed>(
          CallDismissed.$_createMessage);
  static CallDismissed? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get roomId => $_getN(1);
  @$pb.TagNumber(2)
  set roomId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRoomId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRoomId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallEndReason get reason => $_getN(2);
  @$pb.TagNumber(3)
  set reason(CallEndReason value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasReason() => $_has(2);
  @$pb.TagNumber(3)
  void clearReason() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get handledByDeviceId => $_getN(3);
  @$pb.TagNumber(4)
  set handledByDeviceId($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasHandledByDeviceId() => $_has(3);
  @$pb.TagNumber(4)
  void clearHandledByDeviceId() => $_clearField(4);
}

class CallMediaUpgradeRequest extends $pb.GeneratedMessage {
  factory CallMediaUpgradeRequest({
    $core.List<$core.int>? callId,
    CallKind? targetKind,
  }) {
    final result = CallMediaUpgradeRequest._();
    if (callId != null) result.callId = callId;
    if (targetKind != null) result.targetKind = targetKind;
    return result;
  }

  CallMediaUpgradeRequest._();

  factory CallMediaUpgradeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeRequest()..mergeFromBuffer(data, registry);
  factory CallMediaUpgradeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaUpgradeRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaUpgradeRequest.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..aE<CallKind>(2, _omitFieldNames ? '' : 'targetKind',
        enumValues: CallKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeRequest copyWith(
          void Function(CallMediaUpgradeRequest) updates) =>
      super.copyWith((message) => updates(message as CallMediaUpgradeRequest))
          as CallMediaUpgradeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CallMediaUpgradeRequest() / CallMediaUpgradeRequest.new instead')
  static CallMediaUpgradeRequest create() => CallMediaUpgradeRequest._();
  static $pb.GeneratedMessage $_createMessage() => CallMediaUpgradeRequest._();
  @$core.override
  CallMediaUpgradeRequest createEmptyInstance() => CallMediaUpgradeRequest._();
  @$core.pragma('dart2js:noInline')
  static CallMediaUpgradeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaUpgradeRequest>(
          CallMediaUpgradeRequest.$_createMessage);
  static CallMediaUpgradeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  CallKind get targetKind => $_getN(1);
  @$pb.TagNumber(2)
  set targetKind(CallKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetKind() => $_clearField(2);
}

class CallMediaUpgradeRequested extends $pb.GeneratedMessage {
  factory CallMediaUpgradeRequested({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? requesterUserId,
    CallKind? targetKind,
    $fixnum.Int64? expiresAtMs,
  }) {
    final result = CallMediaUpgradeRequested._();
    if (callId != null) result.callId = callId;
    if (requesterUserId != null) result.requesterUserId = requesterUserId;
    if (targetKind != null) result.targetKind = targetKind;
    if (expiresAtMs != null) result.expiresAtMs = expiresAtMs;
    return result;
  }

  CallMediaUpgradeRequested._();

  factory CallMediaUpgradeRequested.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeRequested()..mergeFromBuffer(data, registry);
  factory CallMediaUpgradeRequested.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeRequested()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaUpgradeRequested',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaUpgradeRequested.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'requesterUserId', $pb.PbFieldType.OY)
    ..aE<CallKind>(3, _omitFieldNames ? '' : 'targetKind',
        enumValues: CallKind.values)
    ..aInt64(4, _omitFieldNames ? '' : 'expiresAtMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeRequested clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeRequested copyWith(
          void Function(CallMediaUpgradeRequested) updates) =>
      super.copyWith((message) => updates(message as CallMediaUpgradeRequested))
          as CallMediaUpgradeRequested;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CallMediaUpgradeRequested() / CallMediaUpgradeRequested.new instead')
  static CallMediaUpgradeRequested create() => CallMediaUpgradeRequested._();
  static $pb.GeneratedMessage $_createMessage() =>
      CallMediaUpgradeRequested._();
  @$core.override
  CallMediaUpgradeRequested createEmptyInstance() =>
      CallMediaUpgradeRequested._();
  @$core.pragma('dart2js:noInline')
  static CallMediaUpgradeRequested getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaUpgradeRequested>(
          CallMediaUpgradeRequested.$_createMessage);
  static CallMediaUpgradeRequested? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get requesterUserId => $_getN(1);
  @$pb.TagNumber(2)
  set requesterUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRequesterUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearRequesterUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallKind get targetKind => $_getN(2);
  @$pb.TagNumber(3)
  set targetKind(CallKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasTargetKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearTargetKind() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get expiresAtMs => $_getI64(3);
  @$pb.TagNumber(4)
  set expiresAtMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAtMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAtMs() => $_clearField(4);
}

class CallMediaUpgradeRespond extends $pb.GeneratedMessage {
  factory CallMediaUpgradeRespond({
    $core.List<$core.int>? callId,
    $core.bool? accepted,
  }) {
    final result = CallMediaUpgradeRespond._();
    if (callId != null) result.callId = callId;
    if (accepted != null) result.accepted = accepted;
    return result;
  }

  CallMediaUpgradeRespond._();

  factory CallMediaUpgradeRespond.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeRespond()..mergeFromBuffer(data, registry);
  factory CallMediaUpgradeRespond.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeRespond()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaUpgradeRespond',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaUpgradeRespond.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..aOB(2, _omitFieldNames ? '' : 'accepted')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeRespond clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeRespond copyWith(
          void Function(CallMediaUpgradeRespond) updates) =>
      super.copyWith((message) => updates(message as CallMediaUpgradeRespond))
          as CallMediaUpgradeRespond;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CallMediaUpgradeRespond() / CallMediaUpgradeRespond.new instead')
  static CallMediaUpgradeRespond create() => CallMediaUpgradeRespond._();
  static $pb.GeneratedMessage $_createMessage() => CallMediaUpgradeRespond._();
  @$core.override
  CallMediaUpgradeRespond createEmptyInstance() => CallMediaUpgradeRespond._();
  @$core.pragma('dart2js:noInline')
  static CallMediaUpgradeRespond getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaUpgradeRespond>(
          CallMediaUpgradeRespond.$_createMessage);
  static CallMediaUpgradeRespond? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get accepted => $_getBF(1);
  @$pb.TagNumber(2)
  set accepted($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAccepted() => $_has(1);
  @$pb.TagNumber(2)
  void clearAccepted() => $_clearField(2);
}

class CallMediaUpgradeResponded extends $pb.GeneratedMessage {
  factory CallMediaUpgradeResponded({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? responderUserId,
    $core.bool? accepted,
    CallKind? currentKind,
  }) {
    final result = CallMediaUpgradeResponded._();
    if (callId != null) result.callId = callId;
    if (responderUserId != null) result.responderUserId = responderUserId;
    if (accepted != null) result.accepted = accepted;
    if (currentKind != null) result.currentKind = currentKind;
    return result;
  }

  CallMediaUpgradeResponded._();

  factory CallMediaUpgradeResponded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeResponded()..mergeFromBuffer(data, registry);
  factory CallMediaUpgradeResponded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaUpgradeResponded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaUpgradeResponded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaUpgradeResponded.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'responderUserId', $pb.PbFieldType.OY)
    ..aOB(3, _omitFieldNames ? '' : 'accepted')
    ..aE<CallKind>(4, _omitFieldNames ? '' : 'currentKind',
        enumValues: CallKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeResponded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaUpgradeResponded copyWith(
          void Function(CallMediaUpgradeResponded) updates) =>
      super.copyWith((message) => updates(message as CallMediaUpgradeResponded))
          as CallMediaUpgradeResponded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CallMediaUpgradeResponded() / CallMediaUpgradeResponded.new instead')
  static CallMediaUpgradeResponded create() => CallMediaUpgradeResponded._();
  static $pb.GeneratedMessage $_createMessage() =>
      CallMediaUpgradeResponded._();
  @$core.override
  CallMediaUpgradeResponded createEmptyInstance() =>
      CallMediaUpgradeResponded._();
  @$core.pragma('dart2js:noInline')
  static CallMediaUpgradeResponded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaUpgradeResponded>(
          CallMediaUpgradeResponded.$_createMessage);
  static CallMediaUpgradeResponded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get responderUserId => $_getN(1);
  @$pb.TagNumber(2)
  set responderUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasResponderUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearResponderUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get accepted => $_getBF(2);
  @$pb.TagNumber(3)
  set accepted($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAccepted() => $_has(2);
  @$pb.TagNumber(3)
  void clearAccepted() => $_clearField(3);

  @$pb.TagNumber(4)
  CallKind get currentKind => $_getN(3);
  @$pb.TagNumber(4)
  set currentKind(CallKind value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCurrentKind() => $_has(3);
  @$pb.TagNumber(4)
  void clearCurrentKind() => $_clearField(4);
}

class CallMediaDowngrade extends $pb.GeneratedMessage {
  factory CallMediaDowngrade({
    $core.List<$core.int>? callId,
    CallKind? targetKind,
  }) {
    final result = CallMediaDowngrade._();
    if (callId != null) result.callId = callId;
    if (targetKind != null) result.targetKind = targetKind;
    return result;
  }

  CallMediaDowngrade._();

  factory CallMediaDowngrade.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaDowngrade()..mergeFromBuffer(data, registry);
  factory CallMediaDowngrade.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaDowngrade()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaDowngrade',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaDowngrade.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..aE<CallKind>(2, _omitFieldNames ? '' : 'targetKind',
        enumValues: CallKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaDowngrade clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaDowngrade copyWith(void Function(CallMediaDowngrade) updates) =>
      super.copyWith((message) => updates(message as CallMediaDowngrade))
          as CallMediaDowngrade;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallMediaDowngrade() / CallMediaDowngrade.new instead')
  static CallMediaDowngrade create() => CallMediaDowngrade._();
  static $pb.GeneratedMessage $_createMessage() => CallMediaDowngrade._();
  @$core.override
  CallMediaDowngrade createEmptyInstance() => CallMediaDowngrade._();
  @$core.pragma('dart2js:noInline')
  static CallMediaDowngrade getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaDowngrade>(
          CallMediaDowngrade.$_createMessage);
  static CallMediaDowngrade? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  CallKind get targetKind => $_getN(1);
  @$pb.TagNumber(2)
  set targetKind(CallKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTargetKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearTargetKind() => $_clearField(2);
}

class CallMediaDowngraded extends $pb.GeneratedMessage {
  factory CallMediaDowngraded({
    $core.List<$core.int>? callId,
    $core.List<$core.int>? actorUserId,
    CallKind? currentKind,
  }) {
    final result = CallMediaDowngraded._();
    if (callId != null) result.callId = callId;
    if (actorUserId != null) result.actorUserId = actorUserId;
    if (currentKind != null) result.currentKind = currentKind;
    return result;
  }

  CallMediaDowngraded._();

  factory CallMediaDowngraded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaDowngraded()..mergeFromBuffer(data, registry);
  factory CallMediaDowngraded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaDowngraded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaDowngraded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaDowngraded.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'actorUserId', $pb.PbFieldType.OY)
    ..aE<CallKind>(3, _omitFieldNames ? '' : 'currentKind',
        enumValues: CallKind.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaDowngraded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaDowngraded copyWith(void Function(CallMediaDowngraded) updates) =>
      super.copyWith((message) => updates(message as CallMediaDowngraded))
          as CallMediaDowngraded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use CallMediaDowngraded() / CallMediaDowngraded.new instead')
  static CallMediaDowngraded create() => CallMediaDowngraded._();
  static $pb.GeneratedMessage $_createMessage() => CallMediaDowngraded._();
  @$core.override
  CallMediaDowngraded createEmptyInstance() => CallMediaDowngraded._();
  @$core.pragma('dart2js:noInline')
  static CallMediaDowngraded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaDowngraded>(
          CallMediaDowngraded.$_createMessage);
  static CallMediaDowngraded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get actorUserId => $_getN(1);
  @$pb.TagNumber(2)
  set actorUserId($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasActorUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearActorUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  CallKind get currentKind => $_getN(2);
  @$pb.TagNumber(3)
  set currentKind(CallKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCurrentKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearCurrentKind() => $_clearField(3);
}

class CallRenewMediaGrant extends $pb.GeneratedMessage {
  factory CallRenewMediaGrant({
    $core.List<$core.int>? callId,
  }) {
    final result = CallRenewMediaGrant._();
    if (callId != null) result.callId = callId;
    return result;
  }

  CallRenewMediaGrant._();

  factory CallRenewMediaGrant.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallRenewMediaGrant()..mergeFromBuffer(data, registry);
  factory CallRenewMediaGrant.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallRenewMediaGrant()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallRenewMediaGrant',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallRenewMediaGrant.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallRenewMediaGrant clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallRenewMediaGrant copyWith(void Function(CallRenewMediaGrant) updates) =>
      super.copyWith((message) => updates(message as CallRenewMediaGrant))
          as CallRenewMediaGrant;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use CallRenewMediaGrant() / CallRenewMediaGrant.new instead')
  static CallRenewMediaGrant create() => CallRenewMediaGrant._();
  static $pb.GeneratedMessage $_createMessage() => CallRenewMediaGrant._();
  @$core.override
  CallRenewMediaGrant createEmptyInstance() => CallRenewMediaGrant._();
  @$core.pragma('dart2js:noInline')
  static CallRenewMediaGrant getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallRenewMediaGrant>(
          CallRenewMediaGrant.$_createMessage);
  static CallRenewMediaGrant? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);
}

class CallMediaGrantRenewed extends $pb.GeneratedMessage {
  factory CallMediaGrantRenewed({
    $core.List<$core.int>? callId,
    CallMediaGrant? mediaGrant,
  }) {
    final result = CallMediaGrantRenewed._();
    if (callId != null) result.callId = callId;
    if (mediaGrant != null) result.mediaGrant = mediaGrant;
    return result;
  }

  CallMediaGrantRenewed._();

  factory CallMediaGrantRenewed.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaGrantRenewed()..mergeFromBuffer(data, registry);
  factory CallMediaGrantRenewed.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallMediaGrantRenewed()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallMediaGrantRenewed',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallMediaGrantRenewed.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'callId', $pb.PbFieldType.OY)
    ..aOM<CallMediaGrant>(2, _omitFieldNames ? '' : 'mediaGrant',
        subBuilder: CallMediaGrant.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaGrantRenewed clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallMediaGrantRenewed copyWith(
          void Function(CallMediaGrantRenewed) updates) =>
      super.copyWith((message) => updates(message as CallMediaGrantRenewed))
          as CallMediaGrantRenewed;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CallMediaGrantRenewed() / CallMediaGrantRenewed.new instead')
  static CallMediaGrantRenewed create() => CallMediaGrantRenewed._();
  static $pb.GeneratedMessage $_createMessage() => CallMediaGrantRenewed._();
  @$core.override
  CallMediaGrantRenewed createEmptyInstance() => CallMediaGrantRenewed._();
  @$core.pragma('dart2js:noInline')
  static CallMediaGrantRenewed getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CallMediaGrantRenewed>(
          CallMediaGrantRenewed.$_createMessage);
  static CallMediaGrantRenewed? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get callId => $_getN(0);
  @$pb.TagNumber(1)
  set callId($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCallId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCallId() => $_clearField(1);

  @$pb.TagNumber(2)
  CallMediaGrant get mediaGrant => $_getN(1);
  @$pb.TagNumber(2)
  set mediaGrant(CallMediaGrant value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMediaGrant() => $_has(1);
  @$pb.TagNumber(2)
  void clearMediaGrant() => $_clearField(2);
  @$pb.TagNumber(2)
  CallMediaGrant ensureMediaGrant() => $_ensure(1);
}

class CallSyncActive extends $pb.GeneratedMessage {
  factory CallSyncActive() => CallSyncActive._();

  CallSyncActive._();

  factory CallSyncActive.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallSyncActive()..mergeFromBuffer(data, registry);
  factory CallSyncActive.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallSyncActive()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallSyncActive',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallSyncActive.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallSyncActive clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallSyncActive copyWith(void Function(CallSyncActive) updates) =>
      super.copyWith((message) => updates(message as CallSyncActive))
          as CallSyncActive;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallSyncActive() / CallSyncActive.new instead')
  static CallSyncActive create() => CallSyncActive._();
  static $pb.GeneratedMessage $_createMessage() => CallSyncActive._();
  @$core.override
  CallSyncActive createEmptyInstance() => CallSyncActive._();
  @$core.pragma('dart2js:noInline')
  static CallSyncActive getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallSyncActive>(
          CallSyncActive.$_createMessage);
  static CallSyncActive? _defaultInstance;
}

class CallActiveState extends $pb.GeneratedMessage {
  factory CallActiveState({
    CallSessionSnapshot? activeCall,
    CallMediaGrant? mediaGrant,
  }) {
    final result = CallActiveState._();
    if (activeCall != null) result.activeCall = activeCall;
    if (mediaGrant != null) result.mediaGrant = mediaGrant;
    return result;
  }

  CallActiveState._();

  factory CallActiveState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallActiveState()..mergeFromBuffer(data, registry);
  factory CallActiveState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CallActiveState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CallActiveState',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'im.realtime'),
      createEmptyInstance: CallActiveState.$_createMessage)
    ..aOM<CallSessionSnapshot>(1, _omitFieldNames ? '' : 'activeCall',
        subBuilder: CallSessionSnapshot.$_createMessage)
    ..aOM<CallMediaGrant>(2, _omitFieldNames ? '' : 'mediaGrant',
        subBuilder: CallMediaGrant.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallActiveState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CallActiveState copyWith(void Function(CallActiveState) updates) =>
      super.copyWith((message) => updates(message as CallActiveState))
          as CallActiveState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CallActiveState() / CallActiveState.new instead')
  static CallActiveState create() => CallActiveState._();
  static $pb.GeneratedMessage $_createMessage() => CallActiveState._();
  @$core.override
  CallActiveState createEmptyInstance() => CallActiveState._();
  @$core.pragma('dart2js:noInline')
  static CallActiveState getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CallActiveState>(
          CallActiveState.$_createMessage);
  static CallActiveState? _defaultInstance;

  @$pb.TagNumber(1)
  CallSessionSnapshot get activeCall => $_getN(0);
  @$pb.TagNumber(1)
  set activeCall(CallSessionSnapshot value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasActiveCall() => $_has(0);
  @$pb.TagNumber(1)
  void clearActiveCall() => $_clearField(1);
  @$pb.TagNumber(1)
  CallSessionSnapshot ensureActiveCall() => $_ensure(0);

  @$pb.TagNumber(2)
  CallMediaGrant get mediaGrant => $_getN(1);
  @$pb.TagNumber(2)
  set mediaGrant(CallMediaGrant value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMediaGrant() => $_has(1);
  @$pb.TagNumber(2)
  void clearMediaGrant() => $_clearField(2);
  @$pb.TagNumber(2)
  CallMediaGrant ensureMediaGrant() => $_ensure(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
