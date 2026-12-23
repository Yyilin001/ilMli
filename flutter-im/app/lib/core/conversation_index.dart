import 'dart:typed_data';

import 'models.dart';

/// Order-statistic treap tuned for Dart's generational tracing GC.
///
/// Uses single-object [_Node] cells for cache-line locality and zero bounds
/// checks, while providing:
/// - O(log N) [insert], [remove], [at], [rankOf], and [tryUpdateInPlace]
/// - O(log N + K) [slice]
/// - O(N) Cartesian tree [rebuildFromSorted] and [copyOrderedIds]
class ConversationIndex {
  ConversationIndex({int Function(Conversation, Conversation)? compare})
    : _ordering = compare ?? _compare;

  final int Function(Conversation, Conversation) _ordering;
  int _rngState = 0x9E3779B9;
  _Node? _root;

  int get length => _size(_root);
  bool get isEmpty => _root == null;

  void clear() {
    _root = null;
  }

  void insert(Conversation value) {
    _root = _insert(_root, _Node(value, _nextPriority()));
  }

  void remove(Conversation value) {
    if (_root == null) return;
    _root = _remove(_root, value);
  }

  /// Single-pass replace-or-remove:
  /// - If [next] stays strictly between [old]'s inorder predecessor and
  ///   successor, updates the node in place and returns `false` (no reorder).
  /// - Otherwise removes [old] during the same traversal and returns `true`
  ///   so the caller can insert [next].
  bool replaceOrRemove(Conversation old, Conversation next) {
    if (_root == null) return true;
    var reordered = false;
    _root = _replaceOrRemove(_root, old, next, null, null, () {
      reordered = true;
    });
    return reordered;
  }

  _Node? _replaceOrRemove(
    _Node? root,
    Conversation old,
    Conversation next,
    _Node? predAncestor,
    _Node? succAncestor,
    void Function() markReordered,
  ) {
    if (root == null) return null;
    final cmp = _ordering(old, root.value);
    if (cmp == 0) {
      var pred = root.left;
      if (pred != null) {
        while (pred!.right != null) {
          pred = pred.right;
        }
      } else {
        pred = predAncestor;
      }
      var succ = root.right;
      if (succ != null) {
        while (succ!.left != null) {
          succ = succ.left;
        }
      } else {
        succ = succAncestor;
      }
      if ((pred == null || _ordering(pred.value, next) < 0) &&
          (succ == null || _ordering(next, succ.value) < 0)) {
        root.value = next;
        return root;
      }
      markReordered();
      return _merge(root.left, root.right);
    }
    if (cmp < 0) {
      root.left = _replaceOrRemove(
        root.left,
        old,
        next,
        predAncestor,
        root,
        markReordered,
      );
    } else {
      root.right = _replaceOrRemove(
        root.right,
        old,
        next,
        root,
        succAncestor,
        markReordered,
      );
    }
    return _refresh(root);
  }

  Conversation at(int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    var node = _root!;
    var remaining = index;
    while (true) {
      final leftSize = _size(node.left);
      if (remaining == leftSize) return node.value;
      if (remaining < leftSize) {
        node = node.left!;
      } else {
        remaining -= leftSize + 1;
        node = node.right!;
      }
    }
  }

  /// Returns the 0-based rank of [value], or -1 if not present. O(log N).
  int rankOf(Conversation value) {
    var node = _root;
    var rank = 0;
    while (node != null) {
      final cmp = _ordering(value, node.value);
      if (cmp == 0) return rank + _size(node.left);
      if (cmp < 0) {
        node = node.left;
      } else {
        rank += _size(node.left) + 1;
        node = node.right;
      }
    }
    return -1;
  }

  /// Returns up to [count] items starting at 0-based [start] in O(log N + K).
  List<Conversation> slice(int start, int count) {
    final total = length;
    if (count <= 0 || start >= total || _root == null) return const [];
    final clampedStart = start < 0 ? 0 : start;
    final end = clampedStart + count > total ? total : clampedStart + count;
    final result = <Conversation>[];
    _collectRange(_root, 0, clampedStart, end, result);
    return result;
  }

  /// Rebuilds the index in O(N) using a monotone Cartesian tree stack when
  /// [sorted] is already ordered by [_ordering] (falls back to sort if not).
  void rebuildFromSorted(List<Conversation> sorted) {
    final n = sorted.length;
    if (n == 0) {
      _root = null;
      return;
    }
    var isSorted = true;
    for (var i = 1; i < n; i++) {
      if (_ordering(sorted[i - 1], sorted[i]) >= 0) {
        isSorted = false;
        break;
      }
    }
    final items =
        isSorted ? sorted : (List<Conversation>.of(sorted)..sort(_ordering));
    final stack = <_Node>[];
    for (var i = 0; i < n; i++) {
      final node = _Node(items[i], _nextPriority());
      _Node? lastPopped;
      while (stack.isNotEmpty && stack.last.priority > node.priority) {
        lastPopped = stack.removeLast();
      }
      node.left = lastPopped;
      if (stack.isNotEmpty) {
        stack.last.right = node;
      }
      stack.add(node);
    }
    _root = stack.first;
    // Post-order size computation via explicit stack (no recursion).
    final order = <_Node>[];
    final work = <_Node>[_root!];
    while (work.isNotEmpty) {
      final curr = work.removeLast();
      order.add(curr);
      if (curr.left != null) work.add(curr.left!);
      if (curr.right != null) work.add(curr.right!);
    }
    for (var i = order.length - 1; i >= 0; i--) {
      _refresh(order[i]);
    }
  }

  Iterable<Conversation> get values sync* {
    final stack = <_Node>[];
    var node = _root;
    while (node != null || stack.isNotEmpty) {
      while (node != null) {
        stack.add(node);
        node = node.left;
      }
      node = stack.removeLast();
      yield node.value;
      node = node.right;
    }
  }

  /// Writes all ordered conversation IDs into a compact [Int32List] in O(N).
  Int32List copyOrderedIds() {
    final n = length;
    final out = Int32List(n);
    if (_root == null) return out;
    final stack = <_Node>[];
    var outIdx = 0;
    var node = _root;
    while (node != null || stack.isNotEmpty) {
      while (node != null) {
        stack.add(node);
        node = node.left;
      }
      node = stack.removeLast();
      out[outIdx++] = node.value.id;
      node = node.right;
    }
    return out;
  }

  static int _compare(Conversation a, Conversation b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    final recent = b.sequence.compareTo(a.sequence);
    return recent != 0 ? recent : a.id.compareTo(b.id);
  }

  int _nextPriority() {
    var x = _rngState;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= (x >>> 17);
    x ^= (x << 5) & 0xFFFFFFFF;
    _rngState = x == 0 ? 0x6D2B79F5 : x;
    return _rngState & 0x3FFFFFFF;
  }

  static int _size(_Node? node) => node?.size ?? 0;

  static _Node _refresh(_Node node) {
    node.size = 1 + _size(node.left) + _size(node.right);
    return node;
  }

  static _Node _rotateRight(_Node root) {
    final next = root.left!;
    root.left = next.right;
    next.right = _refresh(root);
    return _refresh(next);
  }

  static _Node _rotateLeft(_Node root) {
    final next = root.right!;
    root.right = next.left;
    next.left = _refresh(root);
    return _refresh(next);
  }

  _Node _insert(_Node? root, _Node entry) {
    if (root == null) return entry;
    final comparison = _ordering(entry.value, root.value);
    if (comparison == 0) {
      root.value = entry.value;
    } else if (comparison < 0) {
      root.left = _insert(root.left, entry);
      if (root.left!.priority < root.priority) return _rotateRight(root);
    } else {
      root.right = _insert(root.right, entry);
      if (root.right!.priority < root.priority) return _rotateLeft(root);
    }
    return _refresh(root);
  }

  static _Node? _merge(_Node? left, _Node? right) {
    if (left == null) return right;
    if (right == null) return left;
    if (left.priority < right.priority) {
      left.right = _merge(left.right, right);
      return _refresh(left);
    }
    right.left = _merge(left, right.left);
    return _refresh(right);
  }

  _Node? _remove(_Node? root, Conversation value) {
    if (root == null) return null;
    final comparison = _ordering(value, root.value);
    if (comparison == 0) return _merge(root.left, root.right);
    if (comparison < 0) {
      root.left = _remove(root.left, value);
    } else {
      root.right = _remove(root.right, value);
    }
    return _refresh(root);
  }

  void _collectRange(
    _Node? node,
    int baseIndex,
    int start,
    int end,
    List<Conversation> out,
  ) {
    if (node == null) return;
    final leftSize = _size(node.left);
    final mid = baseIndex + leftSize;
    if (start < mid) {
      _collectRange(node.left, baseIndex, start, end, out);
    }
    if (mid >= start && mid < end) {
      out.add(node.value);
    }
    if (mid + 1 < end) {
      _collectRange(node.right, mid + 1, start, end, out);
    }
  }
}

class _Node {
  _Node(this.value, this.priority);
  Conversation value;
  final int priority;
  _Node? left, right;
  int size = 1;
}
