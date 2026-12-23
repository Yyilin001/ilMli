import 'dart:async';

import 'package:flutter/services.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';

/// Dart side of the first-party Android + iOS `com.stskcxfz.im/call` MethodChannel.
///
/// Connects native iOS CallKit (`CXProviderDelegate.didActivate`) and Android
/// `AudioManager` focus grants symmetrically into [ImCallStateMachine].
final class MethodChannelImCallBridge implements ImNativeCallPlatformBridge {
  MethodChannelImCallBridge({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('com.stskcxfz.im/call') {
    _channel.setMethodCallHandler(_handleNativeCallback);
  }

  final MethodChannel _channel;
  void Function()? onAudioSessionActivated;
  void Function()? onAudioSessionDeactivated;
  Future<void> Function(CallId callId)? onNativeAnswerCall;
  Future<void> Function(CallId callId)? onNativeEndCall;
  void Function(CallId callId, bool muted)? onNativeMuteChanged;

  Future<Object?> _handleNativeCallback(MethodCall call) async {
    final args = (call.arguments as Map<Object?, Object?>?) ?? const {};
    switch (call.method) {
      case 'onAudioSessionActivated':
        onAudioSessionActivated?.call();
      case 'onAudioSessionDeactivated':
        onAudioSessionDeactivated?.call();
      case 'onNativeAnswerCall':
        final rawId = args['callId'] as String?;
        if (rawId != null && onNativeAnswerCall != null) {
          await onNativeAnswerCall!(CallId(rawId));
        }
      case 'onNativeEndCall':
        final rawId = args['callId'] as String?;
        if (rawId != null && onNativeEndCall != null) {
          await onNativeEndCall!(CallId(rawId));
        }
      case 'onNativeMuteChanged':
        final rawId = args['callId'] as String?;
        final muted = args['muted'] as bool?;
        if (rawId != null && muted != null) {
          onNativeMuteChanged?.call(CallId(rawId), muted);
        }
    }
    return null;
  }

  @override
  Future<void> reportIncomingCall({
    required CallId callId,
    required String callerDisplayName,
    required bool isVideo,
  }) async {
    try {
      await _channel.invokeMethod<void>('reportIncomingCall', <String, Object>{
        'callId': callId.rawValue,
        'callerDisplayName': callerDisplayName,
        'isVideo': isVideo,
      });
    } on MissingPluginException {
      // Safe no-op in headless widget tests or desktop preview.
    }
  }

  @override
  Future<void> reportOutgoingCallStarted({
    required CallId callId,
    required String calleeDisplayName,
    required bool isVideo,
  }) async {
    try {
      await _channel.invokeMethod<void>(
        'reportOutgoingCallStarted',
        <String, Object>{
          'callId': callId.rawValue,
          'calleeDisplayName': calleeDisplayName,
          'isVideo': isVideo,
        },
      );
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    }
  }

  @override
  Future<bool> ensureCallPermissions({required bool isVideo}) async {
    try {
      final granted = await _channel.invokeMethod<bool>(
        'ensureCallPermissions',
        <String, Object>{'isVideo': isVideo},
      );
      return granted ?? true;
    } on MissingPluginException {
      return true;
    }
  }

  @override
  Future<void> reportIncomingCallAnswered(
    CallId callId, {
    required bool isVideo,
  }) async {
    try {
      await _channel.invokeMethod<void>(
        'reportIncomingCallAnswered',
        <String, Object>{
          'callId': callId.rawValue,
          'isVideo': isVideo,
        },
      );
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    }
  }

  @override
  Future<void> reportCallConnected(
    CallId callId, {
    bool isOutgoing = true,
    bool speakerOn = false,
  }) async {
    try {
      await _channel.invokeMethod<void>('reportCallConnected', <String, Object>{
        'callId': callId.rawValue,
        'isOutgoing': isOutgoing,
        'speakerOn': speakerOn,
      });
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    }
  }

  @override
  Future<void> reportCallEnded(CallId callId, CallEndReason reason) async {
    try {
      await _channel.invokeMethod<void>('reportCallEnded', <String, Object>{
        'callId': callId.rawValue,
        'reason': reason.name,
      });
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    }
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setSpeakerphoneOn', <String, Object>{
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
  }
}
