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

import 'package:protobuf/protobuf.dart' as $pb;

class FrameCompression extends $pb.ProtobufEnum {
  static const FrameCompression FRAME_COMPRESSION_UNSPECIFIED =
      FrameCompression._(
          0, _omitEnumNames ? '' : 'FRAME_COMPRESSION_UNSPECIFIED');
  static const FrameCompression FRAME_COMPRESSION_ZLIB =
      FrameCompression._(1, _omitEnumNames ? '' : 'FRAME_COMPRESSION_ZLIB');

  static const $core.List<FrameCompression> values = <FrameCompression>[
    FRAME_COMPRESSION_UNSPECIFIED,
    FRAME_COMPRESSION_ZLIB,
  ];

  static final $core.List<FrameCompression?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static FrameCompression? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const FrameCompression._(super.value, super.name);
}

class RoomKind extends $pb.ProtobufEnum {
  static const RoomKind ROOM_KIND_UNSPECIFIED =
      RoomKind._(0, _omitEnumNames ? '' : 'ROOM_KIND_UNSPECIFIED');
  static const RoomKind ROOM_KIND_DIRECT =
      RoomKind._(1, _omitEnumNames ? '' : 'ROOM_KIND_DIRECT');
  static const RoomKind ROOM_KIND_GROUP =
      RoomKind._(2, _omitEnumNames ? '' : 'ROOM_KIND_GROUP');

  static const $core.List<RoomKind> values = <RoomKind>[
    ROOM_KIND_UNSPECIFIED,
    ROOM_KIND_DIRECT,
    ROOM_KIND_GROUP,
  ];

  static final $core.List<RoomKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static RoomKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RoomKind._(super.value, super.name);
}

class GroupCapacityClass extends $pb.ProtobufEnum {
  static const GroupCapacityClass GROUP_CAPACITY_CLASS_UNSPECIFIED =
      GroupCapacityClass._(
          0, _omitEnumNames ? '' : 'GROUP_CAPACITY_CLASS_UNSPECIFIED');
  static const GroupCapacityClass GROUP_CAPACITY_CLASS_STANDARD =
      GroupCapacityClass._(
          1, _omitEnumNames ? '' : 'GROUP_CAPACITY_CLASS_STANDARD');
  static const GroupCapacityClass GROUP_CAPACITY_CLASS_LARGE =
      GroupCapacityClass._(
          2, _omitEnumNames ? '' : 'GROUP_CAPACITY_CLASS_LARGE');

  static const $core.List<GroupCapacityClass> values = <GroupCapacityClass>[
    GROUP_CAPACITY_CLASS_UNSPECIFIED,
    GROUP_CAPACITY_CLASS_STANDARD,
    GROUP_CAPACITY_CLASS_LARGE,
  ];

  static final $core.List<GroupCapacityClass?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static GroupCapacityClass? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const GroupCapacityClass._(super.value, super.name);
}

class RoomMembershipRole extends $pb.ProtobufEnum {
  static const RoomMembershipRole ROOM_MEMBERSHIP_ROLE_UNSPECIFIED =
      RoomMembershipRole._(
          0, _omitEnumNames ? '' : 'ROOM_MEMBERSHIP_ROLE_UNSPECIFIED');
  static const RoomMembershipRole ROOM_MEMBERSHIP_ROLE_OWNER =
      RoomMembershipRole._(
          1, _omitEnumNames ? '' : 'ROOM_MEMBERSHIP_ROLE_OWNER');
  static const RoomMembershipRole ROOM_MEMBERSHIP_ROLE_ADMIN =
      RoomMembershipRole._(
          2, _omitEnumNames ? '' : 'ROOM_MEMBERSHIP_ROLE_ADMIN');
  static const RoomMembershipRole ROOM_MEMBERSHIP_ROLE_MEMBER =
      RoomMembershipRole._(
          3, _omitEnumNames ? '' : 'ROOM_MEMBERSHIP_ROLE_MEMBER');

  static const $core.List<RoomMembershipRole> values = <RoomMembershipRole>[
    ROOM_MEMBERSHIP_ROLE_UNSPECIFIED,
    ROOM_MEMBERSHIP_ROLE_OWNER,
    ROOM_MEMBERSHIP_ROLE_ADMIN,
    ROOM_MEMBERSHIP_ROLE_MEMBER,
  ];

  static final $core.List<RoomMembershipRole?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static RoomMembershipRole? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RoomMembershipRole._(super.value, super.name);
}

class GroupPermissionKind extends $pb.ProtobufEnum {
  static const GroupPermissionKind GROUP_PERMISSION_KIND_UNSPECIFIED =
      GroupPermissionKind._(
          0, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_UNSPECIFIED');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_SEND_MESSAGES =
      GroupPermissionKind._(
          1, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_SEND_MESSAGES');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_INVITE_MEMBERS =
      GroupPermissionKind._(
          2, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_INVITE_MEMBERS');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_REMOVE_MEMBERS =
      GroupPermissionKind._(
          3, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_REMOVE_MEMBERS');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_CHANGE_MEMBER_ROLES =
      GroupPermissionKind._(
          4, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_CHANGE_MEMBER_ROLES');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_PIN_MESSAGES =
      GroupPermissionKind._(
          5, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_PIN_MESSAGES');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_MANAGE_ANNOUNCEMENTS =
      GroupPermissionKind._(6,
          _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_MANAGE_ANNOUNCEMENTS');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_MODERATE_MESSAGES =
      GroupPermissionKind._(
          7, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_MODERATE_MESSAGES');
  static const GroupPermissionKind GROUP_PERMISSION_KIND_MUTE_MEMBERS =
      GroupPermissionKind._(
          8, _omitEnumNames ? '' : 'GROUP_PERMISSION_KIND_MUTE_MEMBERS');

  static const $core.List<GroupPermissionKind> values = <GroupPermissionKind>[
    GROUP_PERMISSION_KIND_UNSPECIFIED,
    GROUP_PERMISSION_KIND_SEND_MESSAGES,
    GROUP_PERMISSION_KIND_INVITE_MEMBERS,
    GROUP_PERMISSION_KIND_REMOVE_MEMBERS,
    GROUP_PERMISSION_KIND_CHANGE_MEMBER_ROLES,
    GROUP_PERMISSION_KIND_PIN_MESSAGES,
    GROUP_PERMISSION_KIND_MANAGE_ANNOUNCEMENTS,
    GROUP_PERMISSION_KIND_MODERATE_MESSAGES,
    GROUP_PERMISSION_KIND_MUTE_MEMBERS,
  ];

  static final $core.List<GroupPermissionKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static GroupPermissionKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const GroupPermissionKind._(super.value, super.name);
}

class MembershipChangeAction extends $pb.ProtobufEnum {
  static const MembershipChangeAction MEMBERSHIP_CHANGE_ACTION_UNSPECIFIED =
      MembershipChangeAction._(
          0, _omitEnumNames ? '' : 'MEMBERSHIP_CHANGE_ACTION_UNSPECIFIED');
  static const MembershipChangeAction MEMBERSHIP_CHANGE_ACTION_ADD =
      MembershipChangeAction._(
          1, _omitEnumNames ? '' : 'MEMBERSHIP_CHANGE_ACTION_ADD');
  static const MembershipChangeAction MEMBERSHIP_CHANGE_ACTION_REMOVE =
      MembershipChangeAction._(
          2, _omitEnumNames ? '' : 'MEMBERSHIP_CHANGE_ACTION_REMOVE');

  static const $core.List<MembershipChangeAction> values =
      <MembershipChangeAction>[
    MEMBERSHIP_CHANGE_ACTION_UNSPECIFIED,
    MEMBERSHIP_CHANGE_ACTION_ADD,
    MEMBERSHIP_CHANGE_ACTION_REMOVE,
  ];

  static final $core.List<MembershipChangeAction?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MembershipChangeAction? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MembershipChangeAction._(super.value, super.name);
}

class MessageEntityKind extends $pb.ProtobufEnum {
  static const MessageEntityKind MESSAGE_ENTITY_KIND_UNSPECIFIED =
      MessageEntityKind._(
          0, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_UNSPECIFIED');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_BOLD =
      MessageEntityKind._(1, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_BOLD');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_ITALIC =
      MessageEntityKind._(
          2, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_ITALIC');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_UNDERLINE =
      MessageEntityKind._(
          3, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_UNDERLINE');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_STRIKETHROUGH =
      MessageEntityKind._(
          4, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_STRIKETHROUGH');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_SPOILER =
      MessageEntityKind._(
          5, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_SPOILER');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_CODE =
      MessageEntityKind._(6, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_CODE');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_PREFORMATTED =
      MessageEntityKind._(
          7, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_PREFORMATTED');
  static const MessageEntityKind MESSAGE_ENTITY_KIND_LINK =
      MessageEntityKind._(8, _omitEnumNames ? '' : 'MESSAGE_ENTITY_KIND_LINK');

  static const $core.List<MessageEntityKind> values = <MessageEntityKind>[
    MESSAGE_ENTITY_KIND_UNSPECIFIED,
    MESSAGE_ENTITY_KIND_BOLD,
    MESSAGE_ENTITY_KIND_ITALIC,
    MESSAGE_ENTITY_KIND_UNDERLINE,
    MESSAGE_ENTITY_KIND_STRIKETHROUGH,
    MESSAGE_ENTITY_KIND_SPOILER,
    MESSAGE_ENTITY_KIND_CODE,
    MESSAGE_ENTITY_KIND_PREFORMATTED,
    MESSAGE_ENTITY_KIND_LINK,
  ];

  static final $core.List<MessageEntityKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static MessageEntityKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageEntityKind._(super.value, super.name);
}

class MediaKind extends $pb.ProtobufEnum {
  static const MediaKind MEDIA_KIND_UNSPECIFIED =
      MediaKind._(0, _omitEnumNames ? '' : 'MEDIA_KIND_UNSPECIFIED');
  static const MediaKind MEDIA_KIND_IMAGE =
      MediaKind._(1, _omitEnumNames ? '' : 'MEDIA_KIND_IMAGE');
  static const MediaKind MEDIA_KIND_ANIMATED_IMAGE =
      MediaKind._(2, _omitEnumNames ? '' : 'MEDIA_KIND_ANIMATED_IMAGE');
  static const MediaKind MEDIA_KIND_VIDEO =
      MediaKind._(3, _omitEnumNames ? '' : 'MEDIA_KIND_VIDEO');
  static const MediaKind MEDIA_KIND_AUDIO =
      MediaKind._(4, _omitEnumNames ? '' : 'MEDIA_KIND_AUDIO');
  static const MediaKind MEDIA_KIND_FILE =
      MediaKind._(5, _omitEnumNames ? '' : 'MEDIA_KIND_FILE');

  static const $core.List<MediaKind> values = <MediaKind>[
    MEDIA_KIND_UNSPECIFIED,
    MEDIA_KIND_IMAGE,
    MEDIA_KIND_ANIMATED_IMAGE,
    MEDIA_KIND_VIDEO,
    MEDIA_KIND_AUDIO,
    MEDIA_KIND_FILE,
  ];

  static final $core.List<MediaKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static MediaKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MediaKind._(super.value, super.name);
}

class ResourceLifecycleState extends $pb.ProtobufEnum {
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_UNSPECIFIED =
      ResourceLifecycleState._(
          0, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_UNSPECIFIED');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_PENDING =
      ResourceLifecycleState._(
          1, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_PENDING');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_VERIFYING =
      ResourceLifecycleState._(
          2, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_VERIFYING');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_SCANNING =
      ResourceLifecycleState._(
          3, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_SCANNING');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_PROCESSING =
      ResourceLifecycleState._(
          4, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_PROCESSING');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_READY =
      ResourceLifecycleState._(
          5, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_READY');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_REJECTED =
      ResourceLifecycleState._(
          6, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_REJECTED');
  static const ResourceLifecycleState
      RESOURCE_LIFECYCLE_STATE_DELETION_PENDING = ResourceLifecycleState._(
          7, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_DELETION_PENDING');
  static const ResourceLifecycleState RESOURCE_LIFECYCLE_STATE_DELETED =
      ResourceLifecycleState._(
          8, _omitEnumNames ? '' : 'RESOURCE_LIFECYCLE_STATE_DELETED');

  static const $core.List<ResourceLifecycleState> values =
      <ResourceLifecycleState>[
    RESOURCE_LIFECYCLE_STATE_UNSPECIFIED,
    RESOURCE_LIFECYCLE_STATE_PENDING,
    RESOURCE_LIFECYCLE_STATE_VERIFYING,
    RESOURCE_LIFECYCLE_STATE_SCANNING,
    RESOURCE_LIFECYCLE_STATE_PROCESSING,
    RESOURCE_LIFECYCLE_STATE_READY,
    RESOURCE_LIFECYCLE_STATE_REJECTED,
    RESOURCE_LIFECYCLE_STATE_DELETION_PENDING,
    RESOURCE_LIFECYCLE_STATE_DELETED,
  ];

  static final $core.List<ResourceLifecycleState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static ResourceLifecycleState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ResourceLifecycleState._(super.value, super.name);
}

class AccountDisplayKind extends $pb.ProtobufEnum {
  static const AccountDisplayKind ACCOUNT_DISPLAY_KIND_UNSPECIFIED =
      AccountDisplayKind._(
          0, _omitEnumNames ? '' : 'ACCOUNT_DISPLAY_KIND_UNSPECIFIED');
  static const AccountDisplayKind ACCOUNT_DISPLAY_KIND_REGULAR =
      AccountDisplayKind._(
          1, _omitEnumNames ? '' : 'ACCOUNT_DISPLAY_KIND_REGULAR');
  static const AccountDisplayKind ACCOUNT_DISPLAY_KIND_SYSTEM =
      AccountDisplayKind._(
          2, _omitEnumNames ? '' : 'ACCOUNT_DISPLAY_KIND_SYSTEM');
  static const AccountDisplayKind ACCOUNT_DISPLAY_KIND_CUSTOMER_SUPPORT =
      AccountDisplayKind._(
          3, _omitEnumNames ? '' : 'ACCOUNT_DISPLAY_KIND_CUSTOMER_SUPPORT');

  static const $core.List<AccountDisplayKind> values = <AccountDisplayKind>[
    ACCOUNT_DISPLAY_KIND_UNSPECIFIED,
    ACCOUNT_DISPLAY_KIND_REGULAR,
    ACCOUNT_DISPLAY_KIND_SYSTEM,
    ACCOUNT_DISPLAY_KIND_CUSTOMER_SUPPORT,
  ];

  static final $core.List<AccountDisplayKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static AccountDisplayKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AccountDisplayKind._(super.value, super.name);
}

class ProfileVisibilityState extends $pb.ProtobufEnum {
  static const ProfileVisibilityState PROFILE_VISIBILITY_STATE_UNSPECIFIED =
      ProfileVisibilityState._(
          0, _omitEnumNames ? '' : 'PROFILE_VISIBILITY_STATE_UNSPECIFIED');
  static const ProfileVisibilityState PROFILE_VISIBILITY_STATE_ACTIVE =
      ProfileVisibilityState._(
          1, _omitEnumNames ? '' : 'PROFILE_VISIBILITY_STATE_ACTIVE');
  static const ProfileVisibilityState PROFILE_VISIBILITY_STATE_DELETED =
      ProfileVisibilityState._(
          2, _omitEnumNames ? '' : 'PROFILE_VISIBILITY_STATE_DELETED');
  static const ProfileVisibilityState PROFILE_VISIBILITY_STATE_SUSPENDED =
      ProfileVisibilityState._(
          3, _omitEnumNames ? '' : 'PROFILE_VISIBILITY_STATE_SUSPENDED');
  static const ProfileVisibilityState PROFILE_VISIBILITY_STATE_HIDDEN =
      ProfileVisibilityState._(
          4, _omitEnumNames ? '' : 'PROFILE_VISIBILITY_STATE_HIDDEN');

  static const $core.List<ProfileVisibilityState> values =
      <ProfileVisibilityState>[
    PROFILE_VISIBILITY_STATE_UNSPECIFIED,
    PROFILE_VISIBILITY_STATE_ACTIVE,
    PROFILE_VISIBILITY_STATE_DELETED,
    PROFILE_VISIBILITY_STATE_SUSPENDED,
    PROFILE_VISIBILITY_STATE_HIDDEN,
  ];

  static final $core.List<ProfileVisibilityState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ProfileVisibilityState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ProfileVisibilityState._(super.value, super.name);
}

class StrangerMessagePermission extends $pb.ProtobufEnum {
  static const StrangerMessagePermission
      STRANGER_MESSAGE_PERMISSION_UNSPECIFIED = StrangerMessagePermission._(
          0, _omitEnumNames ? '' : 'STRANGER_MESSAGE_PERMISSION_UNSPECIFIED');
  static const StrangerMessagePermission STRANGER_MESSAGE_PERMISSION_ALLOW =
      StrangerMessagePermission._(
          1, _omitEnumNames ? '' : 'STRANGER_MESSAGE_PERMISSION_ALLOW');
  static const StrangerMessagePermission STRANGER_MESSAGE_PERMISSION_DENY =
      StrangerMessagePermission._(
          2, _omitEnumNames ? '' : 'STRANGER_MESSAGE_PERMISSION_DENY');

  static const $core.List<StrangerMessagePermission> values =
      <StrangerMessagePermission>[
    STRANGER_MESSAGE_PERMISSION_UNSPECIFIED,
    STRANGER_MESSAGE_PERMISSION_ALLOW,
    STRANGER_MESSAGE_PERMISSION_DENY,
  ];

  static final $core.List<StrangerMessagePermission?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static StrangerMessagePermission? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StrangerMessagePermission._(super.value, super.name);
}

class UserAddPermission extends $pb.ProtobufEnum {
  static const UserAddPermission USER_ADD_PERMISSION_UNSPECIFIED =
      UserAddPermission._(
          0, _omitEnumNames ? '' : 'USER_ADD_PERMISSION_UNSPECIFIED');
  static const UserAddPermission USER_ADD_PERMISSION_ALLOW =
      UserAddPermission._(1, _omitEnumNames ? '' : 'USER_ADD_PERMISSION_ALLOW');
  static const UserAddPermission USER_ADD_PERMISSION_DENY =
      UserAddPermission._(2, _omitEnumNames ? '' : 'USER_ADD_PERMISSION_DENY');

  static const $core.List<UserAddPermission> values = <UserAddPermission>[
    USER_ADD_PERMISSION_UNSPECIFIED,
    USER_ADD_PERMISSION_ALLOW,
    USER_ADD_PERMISSION_DENY,
  ];

  static final $core.List<UserAddPermission?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static UserAddPermission? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const UserAddPermission._(super.value, super.name);
}

class RelationshipAction extends $pb.ProtobufEnum {
  static const RelationshipAction RELATIONSHIP_ACTION_UNSPECIFIED =
      RelationshipAction._(
          0, _omitEnumNames ? '' : 'RELATIONSHIP_ACTION_UNSPECIFIED');
  static const RelationshipAction RELATIONSHIP_ACTION_REQUEST =
      RelationshipAction._(
          1, _omitEnumNames ? '' : 'RELATIONSHIP_ACTION_REQUEST');
  static const RelationshipAction RELATIONSHIP_ACTION_ACCEPT =
      RelationshipAction._(
          2, _omitEnumNames ? '' : 'RELATIONSHIP_ACTION_ACCEPT');
  static const RelationshipAction RELATIONSHIP_ACTION_REJECT =
      RelationshipAction._(
          3, _omitEnumNames ? '' : 'RELATIONSHIP_ACTION_REJECT');
  static const RelationshipAction RELATIONSHIP_ACTION_REMOVE =
      RelationshipAction._(
          4, _omitEnumNames ? '' : 'RELATIONSHIP_ACTION_REMOVE');

  static const $core.List<RelationshipAction> values = <RelationshipAction>[
    RELATIONSHIP_ACTION_UNSPECIFIED,
    RELATIONSHIP_ACTION_REQUEST,
    RELATIONSHIP_ACTION_ACCEPT,
    RELATIONSHIP_ACTION_REJECT,
    RELATIONSHIP_ACTION_REMOVE,
  ];

  static final $core.List<RelationshipAction?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static RelationshipAction? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RelationshipAction._(super.value, super.name);
}

class RelationshipState extends $pb.ProtobufEnum {
  static const RelationshipState RELATIONSHIP_STATE_UNSPECIFIED =
      RelationshipState._(
          0, _omitEnumNames ? '' : 'RELATIONSHIP_STATE_UNSPECIFIED');
  static const RelationshipState RELATIONSHIP_STATE_NONE =
      RelationshipState._(1, _omitEnumNames ? '' : 'RELATIONSHIP_STATE_NONE');
  static const RelationshipState RELATIONSHIP_STATE_PENDING =
      RelationshipState._(
          2, _omitEnumNames ? '' : 'RELATIONSHIP_STATE_PENDING');
  static const RelationshipState RELATIONSHIP_STATE_ACCEPTED =
      RelationshipState._(
          3, _omitEnumNames ? '' : 'RELATIONSHIP_STATE_ACCEPTED');

  static const $core.List<RelationshipState> values = <RelationshipState>[
    RELATIONSHIP_STATE_UNSPECIFIED,
    RELATIONSHIP_STATE_NONE,
    RELATIONSHIP_STATE_PENDING,
    RELATIONSHIP_STATE_ACCEPTED,
  ];

  static final $core.List<RelationshipState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static RelationshipState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RelationshipState._(super.value, super.name);
}

class UserBlockAction extends $pb.ProtobufEnum {
  static const UserBlockAction USER_BLOCK_ACTION_UNSPECIFIED =
      UserBlockAction._(
          0, _omitEnumNames ? '' : 'USER_BLOCK_ACTION_UNSPECIFIED');
  static const UserBlockAction USER_BLOCK_ACTION_BLOCK =
      UserBlockAction._(1, _omitEnumNames ? '' : 'USER_BLOCK_ACTION_BLOCK');
  static const UserBlockAction USER_BLOCK_ACTION_UNBLOCK =
      UserBlockAction._(2, _omitEnumNames ? '' : 'USER_BLOCK_ACTION_UNBLOCK');

  static const $core.List<UserBlockAction> values = <UserBlockAction>[
    USER_BLOCK_ACTION_UNSPECIFIED,
    USER_BLOCK_ACTION_BLOCK,
    USER_BLOCK_ACTION_UNBLOCK,
  ];

  static final $core.List<UserBlockAction?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static UserBlockAction? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const UserBlockAction._(super.value, super.name);
}

class RoomMessageTombstoneKind extends $pb.ProtobufEnum {
  static const RoomMessageTombstoneKind
      ROOM_MESSAGE_TOMBSTONE_KIND_UNSPECIFIED = RoomMessageTombstoneKind._(
          0, _omitEnumNames ? '' : 'ROOM_MESSAGE_TOMBSTONE_KIND_UNSPECIFIED');
  static const RoomMessageTombstoneKind ROOM_MESSAGE_TOMBSTONE_KIND_WITHDRAWN =
      RoomMessageTombstoneKind._(
          1, _omitEnumNames ? '' : 'ROOM_MESSAGE_TOMBSTONE_KIND_WITHDRAWN');
  static const RoomMessageTombstoneKind ROOM_MESSAGE_TOMBSTONE_KIND_REDACTED =
      RoomMessageTombstoneKind._(
          2, _omitEnumNames ? '' : 'ROOM_MESSAGE_TOMBSTONE_KIND_REDACTED');

  static const $core.List<RoomMessageTombstoneKind> values =
      <RoomMessageTombstoneKind>[
    ROOM_MESSAGE_TOMBSTONE_KIND_UNSPECIFIED,
    ROOM_MESSAGE_TOMBSTONE_KIND_WITHDRAWN,
    ROOM_MESSAGE_TOMBSTONE_KIND_REDACTED,
  ];

  static final $core.List<RoomMessageTombstoneKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static RoomMessageTombstoneKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RoomMessageTombstoneKind._(super.value, super.name);
}

class TimelineActivityKind extends $pb.ProtobufEnum {
  static const TimelineActivityKind TIMELINE_ACTIVITY_KIND_UNSPECIFIED =
      TimelineActivityKind._(
          0, _omitEnumNames ? '' : 'TIMELINE_ACTIVITY_KIND_UNSPECIFIED');
  static const TimelineActivityKind
      TIMELINE_ACTIVITY_KIND_DIRECT_MESSAGE_RESTRICTED = TimelineActivityKind._(
          1,
          _omitEnumNames
              ? ''
              : 'TIMELINE_ACTIVITY_KIND_DIRECT_MESSAGE_RESTRICTED');
  static const TimelineActivityKind
      TIMELINE_ACTIVITY_KIND_SYSTEM_ACCOUNT_READ_ONLY = TimelineActivityKind._(
          2,
          _omitEnumNames
              ? ''
              : 'TIMELINE_ACTIVITY_KIND_SYSTEM_ACCOUNT_READ_ONLY');

  static const $core.List<TimelineActivityKind> values = <TimelineActivityKind>[
    TIMELINE_ACTIVITY_KIND_UNSPECIFIED,
    TIMELINE_ACTIVITY_KIND_DIRECT_MESSAGE_RESTRICTED,
    TIMELINE_ACTIVITY_KIND_SYSTEM_ACCOUNT_READ_ONLY,
  ];

  static final $core.List<TimelineActivityKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static TimelineActivityKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TimelineActivityKind._(super.value, super.name);
}

/// Alphabetical 1..17 mapping of SnapshotProjectionKey.projectionKind values.
class SnapshotProjectionKind extends $pb.ProtobufEnum {
  static const SnapshotProjectionKind SNAPSHOT_PROJECTION_KIND_UNSPECIFIED =
      SnapshotProjectionKind._(
          0, _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_UNSPECIFIED');
  static const SnapshotProjectionKind SNAPSHOT_PROJECTION_KIND_CONTACT_ALIAS =
      SnapshotProjectionKind._(
          1, _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_CONTACT_ALIAS');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_CONVERSATION_STATE = SnapshotProjectionKind._(2,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_CONVERSATION_STATE');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_DIRECT_READ_RECEIPT = SnapshotProjectionKind._(3,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_DIRECT_READ_RECEIPT');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_DIRECT_ROOM_PROFILE = SnapshotProjectionKind._(4,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_DIRECT_ROOM_PROFILE');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_DIRECT_SENDING_CAPABILITY =
      SnapshotProjectionKind._(
          5,
          _omitEnumNames
              ? ''
              : 'SNAPSHOT_PROJECTION_KIND_DIRECT_SENDING_CAPABILITY');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_FAVORITE_SNAPSHOT = SnapshotProjectionKind._(6,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_FAVORITE_SNAPSHOT');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_LIVE_ACTIVITY_PREFERENCES =
      SnapshotProjectionKind._(
          7,
          _omitEnumNames
              ? ''
              : 'SNAPSHOT_PROJECTION_KIND_LIVE_ACTIVITY_PREFERENCES');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_OWN_READ_WATERMARK = SnapshotProjectionKind._(8,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_OWN_READ_WATERMARK');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_PROFILE_INVALIDATION = SnapshotProjectionKind._(
          9,
          _omitEnumNames
              ? ''
              : 'SNAPSHOT_PROJECTION_KIND_PROFILE_INVALIDATION');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_READ_RECEIPT_PREFERENCES =
      SnapshotProjectionKind._(
          10,
          _omitEnumNames
              ? ''
              : 'SNAPSHOT_PROJECTION_KIND_READ_RECEIPT_PREFERENCES');
  static const SnapshotProjectionKind SNAPSHOT_PROJECTION_KIND_RELATIONSHIP =
      SnapshotProjectionKind._(
          11, _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_RELATIONSHIP');
  static const SnapshotProjectionKind SNAPSHOT_PROJECTION_KIND_ROOM =
      SnapshotProjectionKind._(
          12, _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_ROOM');
  static const SnapshotProjectionKind SNAPSHOT_PROJECTION_KIND_ROOM_HEAD =
      SnapshotProjectionKind._(
          13, _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_ROOM_HEAD');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_STRANGER_MESSAGE_PERMISSION =
      SnapshotProjectionKind._(
          14,
          _omitEnumNames
              ? ''
              : 'SNAPSHOT_PROJECTION_KIND_STRANGER_MESSAGE_PERMISSION');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_TIMELINE_ACTIVITY = SnapshotProjectionKind._(15,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_TIMELINE_ACTIVITY');
  static const SnapshotProjectionKind
      SNAPSHOT_PROJECTION_KIND_USER_ADD_PERMISSION = SnapshotProjectionKind._(
          16,
          _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_USER_ADD_PERMISSION');
  static const SnapshotProjectionKind SNAPSHOT_PROJECTION_KIND_USER_BLOCK =
      SnapshotProjectionKind._(
          17, _omitEnumNames ? '' : 'SNAPSHOT_PROJECTION_KIND_USER_BLOCK');

  static const $core.List<SnapshotProjectionKind> values =
      <SnapshotProjectionKind>[
    SNAPSHOT_PROJECTION_KIND_UNSPECIFIED,
    SNAPSHOT_PROJECTION_KIND_CONTACT_ALIAS,
    SNAPSHOT_PROJECTION_KIND_CONVERSATION_STATE,
    SNAPSHOT_PROJECTION_KIND_DIRECT_READ_RECEIPT,
    SNAPSHOT_PROJECTION_KIND_DIRECT_ROOM_PROFILE,
    SNAPSHOT_PROJECTION_KIND_DIRECT_SENDING_CAPABILITY,
    SNAPSHOT_PROJECTION_KIND_FAVORITE_SNAPSHOT,
    SNAPSHOT_PROJECTION_KIND_LIVE_ACTIVITY_PREFERENCES,
    SNAPSHOT_PROJECTION_KIND_OWN_READ_WATERMARK,
    SNAPSHOT_PROJECTION_KIND_PROFILE_INVALIDATION,
    SNAPSHOT_PROJECTION_KIND_READ_RECEIPT_PREFERENCES,
    SNAPSHOT_PROJECTION_KIND_RELATIONSHIP,
    SNAPSHOT_PROJECTION_KIND_ROOM,
    SNAPSHOT_PROJECTION_KIND_ROOM_HEAD,
    SNAPSHOT_PROJECTION_KIND_STRANGER_MESSAGE_PERMISSION,
    SNAPSHOT_PROJECTION_KIND_TIMELINE_ACTIVITY,
    SNAPSHOT_PROJECTION_KIND_USER_ADD_PERMISSION,
    SNAPSHOT_PROJECTION_KIND_USER_BLOCK,
  ];

  static final $core.List<SnapshotProjectionKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 17);
  static SnapshotProjectionKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SnapshotProjectionKind._(super.value, super.name);
}

class ResourceTransferModeWire extends $pb.ProtobufEnum {
  static const ResourceTransferModeWire
      RESOURCE_TRANSFER_MODE_WIRE_UNSPECIFIED = ResourceTransferModeWire._(
          0, _omitEnumNames ? '' : 'RESOURCE_TRANSFER_MODE_WIRE_UNSPECIFIED');
  static const ResourceTransferModeWire RESOURCE_TRANSFER_MODE_WIRE_HTTP_PUT =
      ResourceTransferModeWire._(
          1, _omitEnumNames ? '' : 'RESOURCE_TRANSFER_MODE_WIRE_HTTP_PUT');
  static const ResourceTransferModeWire
      RESOURCE_TRANSFER_MODE_WIRE_HTTP_FORM_POST = ResourceTransferModeWire._(2,
          _omitEnumNames ? '' : 'RESOURCE_TRANSFER_MODE_WIRE_HTTP_FORM_POST');
  static const ResourceTransferModeWire
      RESOURCE_TRANSFER_MODE_WIRE_HTTP_PART_PUT = ResourceTransferModeWire._(
          3, _omitEnumNames ? '' : 'RESOURCE_TRANSFER_MODE_WIRE_HTTP_PART_PUT');
  static const ResourceTransferModeWire RESOURCE_TRANSFER_MODE_WIRE_HTTP_GET =
      ResourceTransferModeWire._(
          4, _omitEnumNames ? '' : 'RESOURCE_TRANSFER_MODE_WIRE_HTTP_GET');
  static const ResourceTransferModeWire
      RESOURCE_TRANSFER_MODE_WIRE_HTTP_RANGE_GET = ResourceTransferModeWire._(5,
          _omitEnumNames ? '' : 'RESOURCE_TRANSFER_MODE_WIRE_HTTP_RANGE_GET');

  static const $core.List<ResourceTransferModeWire> values =
      <ResourceTransferModeWire>[
    RESOURCE_TRANSFER_MODE_WIRE_UNSPECIFIED,
    RESOURCE_TRANSFER_MODE_WIRE_HTTP_PUT,
    RESOURCE_TRANSFER_MODE_WIRE_HTTP_FORM_POST,
    RESOURCE_TRANSFER_MODE_WIRE_HTTP_PART_PUT,
    RESOURCE_TRANSFER_MODE_WIRE_HTTP_GET,
    RESOURCE_TRANSFER_MODE_WIRE_HTTP_RANGE_GET,
  ];

  static final $core.List<ResourceTransferModeWire?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static ResourceTransferModeWire? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ResourceTransferModeWire._(super.value, super.name);
}

class ResourceTransferHeaderKindWire extends $pb.ProtobufEnum {
  static const ResourceTransferHeaderKindWire
      RESOURCE_TRANSFER_HEADER_KIND_WIRE_UNSPECIFIED =
      ResourceTransferHeaderKindWire._(
          0,
          _omitEnumNames
              ? ''
              : 'RESOURCE_TRANSFER_HEADER_KIND_WIRE_UNSPECIFIED');
  static const ResourceTransferHeaderKindWire
      RESOURCE_TRANSFER_HEADER_KIND_WIRE_CONTENT =
      ResourceTransferHeaderKindWire._(1,
          _omitEnumNames ? '' : 'RESOURCE_TRANSFER_HEADER_KIND_WIRE_CONTENT');
  static const ResourceTransferHeaderKindWire
      RESOURCE_TRANSFER_HEADER_KIND_WIRE_OBJECT_CAPABILITY =
      ResourceTransferHeaderKindWire._(
          2,
          _omitEnumNames
              ? ''
              : 'RESOURCE_TRANSFER_HEADER_KIND_WIRE_OBJECT_CAPABILITY');

  static const $core.List<ResourceTransferHeaderKindWire> values =
      <ResourceTransferHeaderKindWire>[
    RESOURCE_TRANSFER_HEADER_KIND_WIRE_UNSPECIFIED,
    RESOURCE_TRANSFER_HEADER_KIND_WIRE_CONTENT,
    RESOURCE_TRANSFER_HEADER_KIND_WIRE_OBJECT_CAPABILITY,
  ];

  static final $core.List<ResourceTransferHeaderKindWire?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ResourceTransferHeaderKindWire? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ResourceTransferHeaderKindWire._(super.value, super.name);
}

class CallKind extends $pb.ProtobufEnum {
  static const CallKind CALL_KIND_UNSPECIFIED =
      CallKind._(0, _omitEnumNames ? '' : 'CALL_KIND_UNSPECIFIED');
  static const CallKind CALL_KIND_AUDIO =
      CallKind._(1, _omitEnumNames ? '' : 'CALL_KIND_AUDIO');
  static const CallKind CALL_KIND_VIDEO =
      CallKind._(2, _omitEnumNames ? '' : 'CALL_KIND_VIDEO');

  static const $core.List<CallKind> values = <CallKind>[
    CALL_KIND_UNSPECIFIED,
    CALL_KIND_AUDIO,
    CALL_KIND_VIDEO,
  ];

  static final $core.List<CallKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CallKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CallKind._(super.value, super.name);
}

class CallTopology extends $pb.ProtobufEnum {
  static const CallTopology CALL_TOPOLOGY_UNSPECIFIED =
      CallTopology._(0, _omitEnumNames ? '' : 'CALL_TOPOLOGY_UNSPECIFIED');
  static const CallTopology CALL_TOPOLOGY_DIRECT =
      CallTopology._(1, _omitEnumNames ? '' : 'CALL_TOPOLOGY_DIRECT');
  static const CallTopology CALL_TOPOLOGY_GROUP =
      CallTopology._(2, _omitEnumNames ? '' : 'CALL_TOPOLOGY_GROUP');

  static const $core.List<CallTopology> values = <CallTopology>[
    CALL_TOPOLOGY_UNSPECIFIED,
    CALL_TOPOLOGY_DIRECT,
    CALL_TOPOLOGY_GROUP,
  ];

  static final $core.List<CallTopology?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CallTopology? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CallTopology._(super.value, super.name);
}

class CallState extends $pb.ProtobufEnum {
  static const CallState CALL_STATE_UNSPECIFIED =
      CallState._(0, _omitEnumNames ? '' : 'CALL_STATE_UNSPECIFIED');
  static const CallState CALL_STATE_RINGING =
      CallState._(1, _omitEnumNames ? '' : 'CALL_STATE_RINGING');
  static const CallState CALL_STATE_CONNECTING =
      CallState._(2, _omitEnumNames ? '' : 'CALL_STATE_CONNECTING');
  static const CallState CALL_STATE_ACTIVE =
      CallState._(3, _omitEnumNames ? '' : 'CALL_STATE_ACTIVE');
  static const CallState CALL_STATE_ENDED =
      CallState._(4, _omitEnumNames ? '' : 'CALL_STATE_ENDED');

  static const $core.List<CallState> values = <CallState>[
    CALL_STATE_UNSPECIFIED,
    CALL_STATE_RINGING,
    CALL_STATE_CONNECTING,
    CALL_STATE_ACTIVE,
    CALL_STATE_ENDED,
  ];

  static final $core.List<CallState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static CallState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CallState._(super.value, super.name);
}

class CallEndReason extends $pb.ProtobufEnum {
  static const CallEndReason CALL_END_REASON_UNSPECIFIED =
      CallEndReason._(0, _omitEnumNames ? '' : 'CALL_END_REASON_UNSPECIFIED');
  static const CallEndReason CALL_END_REASON_COMPLETED =
      CallEndReason._(1, _omitEnumNames ? '' : 'CALL_END_REASON_COMPLETED');
  static const CallEndReason CALL_END_REASON_CANCELLED =
      CallEndReason._(2, _omitEnumNames ? '' : 'CALL_END_REASON_CANCELLED');
  static const CallEndReason CALL_END_REASON_REJECTED =
      CallEndReason._(3, _omitEnumNames ? '' : 'CALL_END_REASON_REJECTED');
  static const CallEndReason CALL_END_REASON_MISSED =
      CallEndReason._(4, _omitEnumNames ? '' : 'CALL_END_REASON_MISSED');
  static const CallEndReason CALL_END_REASON_BUSY =
      CallEndReason._(5, _omitEnumNames ? '' : 'CALL_END_REASON_BUSY');
  static const CallEndReason CALL_END_REASON_FAILED =
      CallEndReason._(6, _omitEnumNames ? '' : 'CALL_END_REASON_FAILED');
  static const CallEndReason CALL_END_REASON_ANSWERED_ELSEWHERE =
      CallEndReason._(
          7, _omitEnumNames ? '' : 'CALL_END_REASON_ANSWERED_ELSEWHERE');

  static const $core.List<CallEndReason> values = <CallEndReason>[
    CALL_END_REASON_UNSPECIFIED,
    CALL_END_REASON_COMPLETED,
    CALL_END_REASON_CANCELLED,
    CALL_END_REASON_REJECTED,
    CALL_END_REASON_MISSED,
    CALL_END_REASON_BUSY,
    CALL_END_REASON_FAILED,
    CALL_END_REASON_ANSWERED_ELSEWHERE,
  ];

  static final $core.List<CallEndReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static CallEndReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CallEndReason._(super.value, super.name);
}

class CallParticipantRole extends $pb.ProtobufEnum {
  static const CallParticipantRole CALL_PARTICIPANT_ROLE_UNSPECIFIED =
      CallParticipantRole._(
          0, _omitEnumNames ? '' : 'CALL_PARTICIPANT_ROLE_UNSPECIFIED');
  static const CallParticipantRole CALL_PARTICIPANT_ROLE_CALLER =
      CallParticipantRole._(
          1, _omitEnumNames ? '' : 'CALL_PARTICIPANT_ROLE_CALLER');
  static const CallParticipantRole CALL_PARTICIPANT_ROLE_CALLEE =
      CallParticipantRole._(
          2, _omitEnumNames ? '' : 'CALL_PARTICIPANT_ROLE_CALLEE');
  static const CallParticipantRole CALL_PARTICIPANT_ROLE_MEMBER =
      CallParticipantRole._(
          3, _omitEnumNames ? '' : 'CALL_PARTICIPANT_ROLE_MEMBER');

  static const $core.List<CallParticipantRole> values = <CallParticipantRole>[
    CALL_PARTICIPANT_ROLE_UNSPECIFIED,
    CALL_PARTICIPANT_ROLE_CALLER,
    CALL_PARTICIPANT_ROLE_CALLEE,
    CALL_PARTICIPANT_ROLE_MEMBER,
  ];

  static final $core.List<CallParticipantRole?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static CallParticipantRole? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CallParticipantRole._(super.value, super.name);
}

class CallParticipantState extends $pb.ProtobufEnum {
  static const CallParticipantState CALL_PARTICIPANT_STATE_UNSPECIFIED =
      CallParticipantState._(
          0, _omitEnumNames ? '' : 'CALL_PARTICIPANT_STATE_UNSPECIFIED');
  static const CallParticipantState CALL_PARTICIPANT_STATE_INVITED =
      CallParticipantState._(
          1, _omitEnumNames ? '' : 'CALL_PARTICIPANT_STATE_INVITED');
  static const CallParticipantState CALL_PARTICIPANT_STATE_ACCEPTED =
      CallParticipantState._(
          2, _omitEnumNames ? '' : 'CALL_PARTICIPANT_STATE_ACCEPTED');
  static const CallParticipantState CALL_PARTICIPANT_STATE_JOINED =
      CallParticipantState._(
          3, _omitEnumNames ? '' : 'CALL_PARTICIPANT_STATE_JOINED');
  static const CallParticipantState CALL_PARTICIPANT_STATE_LEFT =
      CallParticipantState._(
          4, _omitEnumNames ? '' : 'CALL_PARTICIPANT_STATE_LEFT');
  static const CallParticipantState CALL_PARTICIPANT_STATE_REJECTED =
      CallParticipantState._(
          5, _omitEnumNames ? '' : 'CALL_PARTICIPANT_STATE_REJECTED');

  static const $core.List<CallParticipantState> values = <CallParticipantState>[
    CALL_PARTICIPANT_STATE_UNSPECIFIED,
    CALL_PARTICIPANT_STATE_INVITED,
    CALL_PARTICIPANT_STATE_ACCEPTED,
    CALL_PARTICIPANT_STATE_JOINED,
    CALL_PARTICIPANT_STATE_LEFT,
    CALL_PARTICIPANT_STATE_REJECTED,
  ];

  static final $core.List<CallParticipantState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static CallParticipantState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CallParticipantState._(super.value, super.name);
}

class PersonalPreferenceReceipt_Kind extends $pb.ProtobufEnum {
  static const PersonalPreferenceReceipt_Kind KIND_UNSPECIFIED =
      PersonalPreferenceReceipt_Kind._(
          0, _omitEnumNames ? '' : 'KIND_UNSPECIFIED');
  static const PersonalPreferenceReceipt_Kind CONVERSATION_STATE =
      PersonalPreferenceReceipt_Kind._(
          1, _omitEnumNames ? '' : 'CONVERSATION_STATE');

  static const $core.List<PersonalPreferenceReceipt_Kind> values =
      <PersonalPreferenceReceipt_Kind>[
    KIND_UNSPECIFIED,
    CONVERSATION_STATE,
  ];

  static final $core.List<PersonalPreferenceReceipt_Kind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static PersonalPreferenceReceipt_Kind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PersonalPreferenceReceipt_Kind._(super.value, super.name);
}

class PersonalPreferenceRejection_Reason extends $pb.ProtobufEnum {
  static const PersonalPreferenceRejection_Reason REASON_UNSPECIFIED =
      PersonalPreferenceRejection_Reason._(
          0, _omitEnumNames ? '' : 'REASON_UNSPECIFIED');
  static const PersonalPreferenceRejection_Reason REVISION_CONFLICT =
      PersonalPreferenceRejection_Reason._(
          1, _omitEnumNames ? '' : 'REVISION_CONFLICT');
  static const PersonalPreferenceRejection_Reason PERMISSION_DENIED =
      PersonalPreferenceRejection_Reason._(
          2, _omitEnumNames ? '' : 'PERMISSION_DENIED');
  static const PersonalPreferenceRejection_Reason NOT_FOUND =
      PersonalPreferenceRejection_Reason._(
          3, _omitEnumNames ? '' : 'NOT_FOUND');
  static const PersonalPreferenceRejection_Reason EXPIRED_UNSUBMITTED =
      PersonalPreferenceRejection_Reason._(
          4, _omitEnumNames ? '' : 'EXPIRED_UNSUBMITTED');

  static const $core.List<PersonalPreferenceRejection_Reason> values =
      <PersonalPreferenceRejection_Reason>[
    REASON_UNSPECIFIED,
    REVISION_CONFLICT,
    PERMISSION_DENIED,
    NOT_FOUND,
    EXPIRED_UNSUBMITTED,
  ];

  static final $core.List<PersonalPreferenceRejection_Reason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static PersonalPreferenceRejection_Reason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PersonalPreferenceRejection_Reason._(super.value, super.name);
}

class MessageSendOperationRecover_Action extends $pb.ProtobufEnum {
  static const MessageSendOperationRecover_Action ACTION_UNSPECIFIED =
      MessageSendOperationRecover_Action._(
          0, _omitEnumNames ? '' : 'ACTION_UNSPECIFIED');
  static const MessageSendOperationRecover_Action QUERY =
      MessageSendOperationRecover_Action._(1, _omitEnumNames ? '' : 'QUERY');
  static const MessageSendOperationRecover_Action CLOSE_IF_ABSENT =
      MessageSendOperationRecover_Action._(
          2, _omitEnumNames ? '' : 'CLOSE_IF_ABSENT');

  static const $core.List<MessageSendOperationRecover_Action> values =
      <MessageSendOperationRecover_Action>[
    ACTION_UNSPECIFIED,
    QUERY,
    CLOSE_IF_ABSENT,
  ];

  static final $core.List<MessageSendOperationRecover_Action?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MessageSendOperationRecover_Action? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageSendOperationRecover_Action._(super.value, super.name);
}

class MessageSendOperationRejection_Reason extends $pb.ProtobufEnum {
  static const MessageSendOperationRejection_Reason REASON_UNSPECIFIED =
      MessageSendOperationRejection_Reason._(
          0, _omitEnumNames ? '' : 'REASON_UNSPECIFIED');
  static const MessageSendOperationRejection_Reason EXPIRED_UNSUBMITTED =
      MessageSendOperationRejection_Reason._(
          1, _omitEnumNames ? '' : 'EXPIRED_UNSUBMITTED');
  static const MessageSendOperationRejection_Reason PERMISSION_DENIED =
      MessageSendOperationRejection_Reason._(
          2, _omitEnumNames ? '' : 'PERMISSION_DENIED');
  static const MessageSendOperationRejection_Reason ROOM_NOT_FOUND =
      MessageSendOperationRejection_Reason._(
          3, _omitEnumNames ? '' : 'ROOM_NOT_FOUND');
  static const MessageSendOperationRejection_Reason INVALID_CONTENT =
      MessageSendOperationRejection_Reason._(
          4, _omitEnumNames ? '' : 'INVALID_CONTENT');
  static const MessageSendOperationRejection_Reason DIRECT_POLICY_DENIED =
      MessageSendOperationRejection_Reason._(
          5, _omitEnumNames ? '' : 'DIRECT_POLICY_DENIED');
  static const MessageSendOperationRejection_Reason CLOSED_UNSUBMITTED =
      MessageSendOperationRejection_Reason._(
          6, _omitEnumNames ? '' : 'CLOSED_UNSUBMITTED');

  static const $core.List<MessageSendOperationRejection_Reason> values =
      <MessageSendOperationRejection_Reason>[
    REASON_UNSPECIFIED,
    EXPIRED_UNSUBMITTED,
    PERMISSION_DENIED,
    ROOM_NOT_FOUND,
    INVALID_CONTENT,
    DIRECT_POLICY_DENIED,
    CLOSED_UNSUBMITTED,
  ];

  static final $core.List<MessageSendOperationRejection_Reason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static MessageSendOperationRejection_Reason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageSendOperationRejection_Reason._(super.value, super.name);
}

class MessageSendOperationRetryHint_Reason extends $pb.ProtobufEnum {
  static const MessageSendOperationRetryHint_Reason REASON_UNSPECIFIED =
      MessageSendOperationRetryHint_Reason._(
          0, _omitEnumNames ? '' : 'REASON_UNSPECIFIED');
  static const MessageSendOperationRetryHint_Reason RATE_LIMITED =
      MessageSendOperationRetryHint_Reason._(
          1, _omitEnumNames ? '' : 'RATE_LIMITED');
  static const MessageSendOperationRetryHint_Reason ADMISSION_UNAVAILABLE =
      MessageSendOperationRetryHint_Reason._(
          2, _omitEnumNames ? '' : 'ADMISSION_UNAVAILABLE');

  static const $core.List<MessageSendOperationRetryHint_Reason> values =
      <MessageSendOperationRetryHint_Reason>[
    REASON_UNSPECIFIED,
    RATE_LIMITED,
    ADMISSION_UNAVAILABLE,
  ];

  static final $core.List<MessageSendOperationRetryHint_Reason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MessageSendOperationRetryHint_Reason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageSendOperationRetryHint_Reason._(super.value, super.name);
}

class PresencePublicationControl_Mode extends $pb.ProtobufEnum {
  static const PresencePublicationControl_Mode UNSPECIFIED =
      PresencePublicationControl_Mode._(0, _omitEnumNames ? '' : 'UNSPECIFIED');
  static const PresencePublicationControl_Mode SUPPRESSED =
      PresencePublicationControl_Mode._(1, _omitEnumNames ? '' : 'SUPPRESSED');
  static const PresencePublicationControl_Mode ALLOW_WHEN_AUTHORIZED =
      PresencePublicationControl_Mode._(
          2, _omitEnumNames ? '' : 'ALLOW_WHEN_AUTHORIZED');

  static const $core.List<PresencePublicationControl_Mode> values =
      <PresencePublicationControl_Mode>[
    UNSPECIFIED,
    SUPPRESSED,
    ALLOW_WHEN_AUTHORIZED,
  ];

  static final $core.List<PresencePublicationControl_Mode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static PresencePublicationControl_Mode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PresencePublicationControl_Mode._(super.value, super.name);
}

class RealtimeCoverage_Scope extends $pb.ProtobufEnum {
  static const RealtimeCoverage_Scope SCOPE_UNSPECIFIED =
      RealtimeCoverage_Scope._(0, _omitEnumNames ? '' : 'SCOPE_UNSPECIFIED');
  static const RealtimeCoverage_Scope ACCOUNT =
      RealtimeCoverage_Scope._(1, _omitEnumNames ? '' : 'ACCOUNT');
  static const RealtimeCoverage_Scope ROOM =
      RealtimeCoverage_Scope._(2, _omitEnumNames ? '' : 'ROOM');
  static const RealtimeCoverage_Scope DIRECTORY =
      RealtimeCoverage_Scope._(3, _omitEnumNames ? '' : 'DIRECTORY');
  static const RealtimeCoverage_Scope PRESENCE =
      RealtimeCoverage_Scope._(4, _omitEnumNames ? '' : 'PRESENCE');
  static const RealtimeCoverage_Scope TYPING =
      RealtimeCoverage_Scope._(5, _omitEnumNames ? '' : 'TYPING');

  static const $core.List<RealtimeCoverage_Scope> values =
      <RealtimeCoverage_Scope>[
    SCOPE_UNSPECIFIED,
    ACCOUNT,
    ROOM,
    DIRECTORY,
    PRESENCE,
    TYPING,
  ];

  static final $core.List<RealtimeCoverage_Scope?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static RealtimeCoverage_Scope? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RealtimeCoverage_Scope._(super.value, super.name);
}

class RealtimeCoverage_State extends $pb.ProtobufEnum {
  static const RealtimeCoverage_State STATE_UNSPECIFIED =
      RealtimeCoverage_State._(0, _omitEnumNames ? '' : 'STATE_UNSPECIFIED');
  static const RealtimeCoverage_State RECOVERING =
      RealtimeCoverage_State._(1, _omitEnumNames ? '' : 'RECOVERING');
  static const RealtimeCoverage_State READY =
      RealtimeCoverage_State._(2, _omitEnumNames ? '' : 'READY');
  static const RealtimeCoverage_State ENDED =
      RealtimeCoverage_State._(3, _omitEnumNames ? '' : 'ENDED');

  static const $core.List<RealtimeCoverage_State> values =
      <RealtimeCoverage_State>[
    STATE_UNSPECIFIED,
    RECOVERING,
    READY,
    ENDED,
  ];

  static final $core.List<RealtimeCoverage_State?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static RealtimeCoverage_State? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RealtimeCoverage_State._(super.value, super.name);
}

class RealtimeCoverage_Reason extends $pb.ProtobufEnum {
  static const RealtimeCoverage_Reason REASON_UNSPECIFIED =
      RealtimeCoverage_Reason._(0, _omitEnumNames ? '' : 'REASON_UNSPECIFIED');
  static const RealtimeCoverage_Reason INSTALLING =
      RealtimeCoverage_Reason._(1, _omitEnumNames ? '' : 'INSTALLING');
  static const RealtimeCoverage_Reason COVERAGE_LOST =
      RealtimeCoverage_Reason._(2, _omitEnumNames ? '' : 'COVERAGE_LOST');
  static const RealtimeCoverage_Reason DEPENDENCY_UNAVAILABLE =
      RealtimeCoverage_Reason._(
          3, _omitEnumNames ? '' : 'DEPENDENCY_UNAVAILABLE');
  static const RealtimeCoverage_Reason CANCELLED =
      RealtimeCoverage_Reason._(4, _omitEnumNames ? '' : 'CANCELLED');

  static const $core.List<RealtimeCoverage_Reason> values =
      <RealtimeCoverage_Reason>[
    REASON_UNSPECIFIED,
    INSTALLING,
    COVERAGE_LOST,
    DEPENDENCY_UNAVAILABLE,
    CANCELLED,
  ];

  static final $core.List<RealtimeCoverage_Reason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static RealtimeCoverage_Reason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RealtimeCoverage_Reason._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
