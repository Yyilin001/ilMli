import 'dart:convert';

import 'package:characters/characters.dart';

enum SearchTextMode {
  literal,
  asciiCaseInsensitive,
  compatibilityCaseInsensitive,
}

final class TextRange {
  const TextRange(this.location, this.length);

  final int location;
  final int length;

  int get end => location + length;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TextRange &&
          other.location == location &&
          other.length == length);

  @override
  int get hashCode => Object.hash(location, length);

  @override
  String toString() => 'TextRange($location, $length)';
}

final class TokenizedText {
  const TokenizedText({
    required this.tokens,
    required this.ranges,
  });

  final List<String> tokens;
  final List<TextRange> ranges;

  String get encodedPhrase => tokens.join(' ');
}

/// Grapheme-level hex tokenizer aligned with `MessageSubstringSearch/CharacterTokenizer.swift`
/// (`grapheme-nfc-ascii-v1`), enabling exact CJK/emoji/ASCII substring matches over SQLite FTS5.
abstract final class CharacterTokenizer {
  static const String version = 'grapheme-nfc-ascii-v1';

  static String encodeForIndex(
    String text, {
    SearchTextMode mode = SearchTextMode.compatibilityCaseInsensitive,
  }) {
    return tokenize(text, mode: mode).encodedPhrase;
  }

  static TokenizedText tokenize(
    String text, {
    SearchTextMode mode = SearchTextMode.compatibilityCaseInsensitive,
  }) {
    final tokens = <String>[];
    final ranges = <TextRange>[];
    var utf16Offset = 0;

    for (final grapheme in text.characters) {
      final utf16Len = grapheme.length;
      final normalized = _normalizeGrapheme(grapheme, mode);
      final encodedBytes = utf8.encode(normalized);
      final buffer = StringBuffer('x');
      for (final byte in encodedBytes) {
        buffer.write(byte.toRadixString(16).padLeft(2, '0'));
      }
      tokens.add(buffer.toString());
      ranges.add(TextRange(utf16Offset, utf16Len));
      utf16Offset += utf16Len;
    }

    return TokenizedText(tokens: tokens, ranges: ranges);
  }

  static String _normalizeGrapheme(String grapheme, SearchTextMode mode) {
    if (mode == SearchTextMode.literal) {
      return grapheme;
    }
    if (grapheme.length == 1) {
      final code = grapheme.codeUnitAt(0);
      if (code >= 0x41 && code <= 0x5A) {
        return String.fromCharCode(code + 32);
      }
      if (code < 0x80) {
        return grapheme;
      }
      if (mode == SearchTextMode.compatibilityCaseInsensitive) {
        // NFKC compatibility mapping for fullwidth ASCII & ideographic space.
        if (code == 0x3000) {
          return ' ';
        }
        if (code >= 0xFF01 && code <= 0xFF5E) {
          final ascii = code - 0xFEE0;
          if (ascii >= 0x41 && ascii <= 0x5A) {
            return String.fromCharCode(ascii + 32);
          }
          return String.fromCharCode(ascii);
        }
      }
    }
    if (mode == SearchTextMode.compatibilityCaseInsensitive) {
      return _foldCompatibilityString(grapheme);
    }
    return grapheme;
  }

  static String _foldCompatibilityString(String input) {
    final buffer = StringBuffer();
    for (final code in input.codeUnits) {
      if (code == 0x3000) {
        buffer.writeCharCode(0x20);
      } else if (code >= 0xFF01 && code <= 0xFF5E) {
        final ascii = code - 0xFEE0;
        buffer.writeCharCode(
          (ascii >= 0x41 && ascii <= 0x5A) ? ascii + 32 : ascii,
        );
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString().toLowerCase();
  }
}

/// KMP pattern matcher returning up to 100 UTF-16 source highlight ranges.
final class SubstringSearchPattern {
  factory SubstringSearchPattern(
    String query, {
    SearchTextMode mode = SearchTextMode.compatibilityCaseInsensitive,
  }) {
    final tokenized = CharacterTokenizer.tokenize(query, mode: mode);
    final tokens = tokenized.tokens;
    final failure = List<int>.filled(tokens.length, 0);
    var matched = 0;
    for (var i = 1; i < tokens.length; i++) {
      while (matched > 0 && tokens[i] != tokens[matched]) {
        matched = failure[matched - 1];
      }
      if (tokens[i] == tokens[matched]) {
        matched++;
      }
      failure[i] = matched;
    }
    return SubstringSearchPattern._(tokens, failure, mode);
  }

  const SubstringSearchPattern._(this.tokens, this._failure, this.mode);

  final List<String> tokens;
  final List<int> _failure;
  final SearchTextMode mode;

  bool get isEmpty => tokens.isEmpty;

  String get encodedFtsPhrase => '"${tokens.join(' ')}"';

  List<TextRange> matchingRanges(String text, {int maxMatches = 100}) {
    if (tokens.isEmpty) {
      return const <TextRange>[];
    }
    final tokenized = CharacterTokenizer.tokenize(text, mode: mode);
    if (tokenized.tokens.length < tokens.length) {
      return const <TextRange>[];
    }

    final results = <TextRange>[];
    var matched = 0;
    for (var i = 0; i < tokenized.tokens.length; i++) {
      final token = tokenized.tokens[i];
      while (matched > 0 && token != tokens[matched]) {
        matched = _failure[matched - 1];
      }
      if (token == tokens[matched]) {
        matched++;
      }
      if (matched == tokens.length) {
        final first = tokenized.ranges[i - tokens.length + 1];
        final last = tokenized.ranges[i];
        final range = TextRange(first.location, last.end - first.location);
        if (results.isEmpty || results.last != range) {
          results.add(range);
        }
        if (results.length >= maxMatches) {
          break;
        }
        matched = _failure[matched - 1];
      }
    }
    return results;
  }

  /// Returns match ranges within the first [characterCount] UTF-16 code units
  /// surrounding the first match, aligned with iOS `previewHighlights` (120 chars).
  List<TextRange> previewRanges(
    String text, {
    int characterCount = 120,
    int maxMatches = 100,
  }) {
    final all = matchingRanges(text, maxMatches: maxMatches);
    if (all.isEmpty || characterCount <= 0) {
      return all;
    }
    final first = all.first;
    final windowEnd = first.location + characterCount;
    return [
      for (final range in all)
        if (range.location < windowEnd) range,
    ];
  }
}
