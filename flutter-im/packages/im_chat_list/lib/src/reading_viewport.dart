import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Custom bidirectional `CustomScrollView` engineered for chat timelines:
/// 1. Keeps the top-visible message stationary during keyboard/window resizes
///    AND when above-viewport items change height (e.g. async image load, edits,
///    withdrawals) while [preserveReadingPosition] is true.
/// 2. Optionally aligns short conversations (content shorter than viewport height)
///    to the TOP of the viewport instead of sticking them to the bottom.
class ChatReadingScrollView extends CustomScrollView {
  const ChatReadingScrollView({
    super.key,
    required this.preserveReadingPosition,
    this.alignShortListToTop = true,
    super.controller,
    super.reverse = true,
    super.center,
    super.physics,
    super.keyboardDismissBehavior,
    super.slivers,
  });

  final bool preserveReadingPosition;
  final bool alignShortListToTop;

  @override
  Widget buildViewport(
    BuildContext context,
    ViewportOffset offset,
    AxisDirection axisDirection,
    List<Widget> slivers,
  ) {
    return ChatReadingViewport(
      offset: offset,
      axisDirection: axisDirection,
      center: center,
      preserveReadingPosition: preserveReadingPosition,
      alignShortListToTop: alignShortListToTop,
      slivers: slivers,
    );
  }
}

class ChatReadingViewport extends Viewport {
  ChatReadingViewport({
    super.key,
    required super.offset,
    required super.axisDirection,
    required super.center,
    required super.slivers,
    required this.preserveReadingPosition,
    required this.alignShortListToTop,
  });

  final bool preserveReadingPosition;
  final bool alignShortListToTop;

  @override
  ChatReadingRenderViewport createRenderObject(BuildContext context) =>
      ChatReadingRenderViewport(
        offset: offset,
        axisDirection: axisDirection,
        crossAxisDirection: Viewport.getDefaultCrossAxisDirection(
          context,
          axisDirection,
        ),
        preserveReadingPosition: preserveReadingPosition,
        alignShortListToTop: alignShortListToTop,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    ChatReadingRenderViewport renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    renderObject
      ..preserveReadingPosition = preserveReadingPosition
      ..alignShortListToTop = alignShortListToTop;
  }
}

/// Lazy sliver that records the actual layout end of its last laid-out child
/// so [ChatReadingRenderViewport] can compute exact row edges without estimates.
class ChatReadingSliver extends SliverList {
  ChatReadingSliver.builder({
    super.key,
    required super.itemBuilder,
    required super.itemCount,
    super.findChildIndexCallback,
  }) : super.builder();

  @override
  RenderSliverList createRenderObject(BuildContext context) =>
      ChatReadingRenderSliver(
        childManager: context as SliverMultiBoxAdaptorElement,
      );
}

class ChatReadingRenderSliver extends RenderSliverList {
  ChatReadingRenderSliver({required super.childManager});

  double lastChildEnd = 0;

  @override
  void performLayout() {
    super.performLayout();
    final last = lastChild;
    if (last != null && last.hasSize && childScrollOffset(last) != null) {
      lastChildEnd = childScrollOffset(last)! + paintExtentOf(last);
    } else {
      lastChildEnd = 0;
    }
  }
}

class ChatReadingRenderViewport extends RenderViewport {
  ChatReadingRenderViewport({
    required super.offset,
    required super.axisDirection,
    required super.crossAxisDirection,
    required this.preserveReadingPosition,
    required this.alignShortListToTop,
  });

  bool preserveReadingPosition;
  bool alignShortListToTop;
  Size? _previousSize;

  (double, double) _rowEdges(
    RenderSliverPadding padding,
    ChatReadingRenderSliver list,
    RenderBox row,
    double height,
  ) {
    final origin = height + offset.pixels;
    final start = list.childScrollOffset(row)!;
    final next = list.childAfter(row);
    final end = next == null
        ? list.lastChildEnd
        : list.childScrollOffset(next)!;
    final insets = padding.padding.resolve(padding.textDirection);
    if (identical(padding, center)) {
      return (origin - insets.bottom - end, origin - insets.bottom - start);
    }
    return (origin + insets.top + start, origin + insets.top + end);
  }

  (RenderBox, double)? _topRow(double height) {
    for (var sliver = firstChild; sliver != null; sliver = childAfter(sliver)) {
      if (sliver is! RenderSliverPadding || sliver.geometry?.visible != true) {
        continue;
      }
      final list = sliver.child;
      if (list is! ChatReadingRenderSliver) continue;
      for (var row = list.firstChild; row != null; row = list.childAfter(row)) {
        final (top, bottom) = _rowEdges(sliver, list, row, height);
        if (top <= 0.01 && bottom > 0) return (row, top);
      }
    }
    return null;
  }

  /// Total laid-out scroll extent across all children (used for short-list top alignment).
  double _totalContentExtent() {
    var total = 0.0;
    for (var sliver = firstChild; sliver != null; sliver = childAfter(sliver)) {
      final geom = sliver.geometry;
      if (geom != null && geom.scrollExtent.isFinite) {
        total += geom.scrollExtent;
      }
    }
    return total;
  }

  @override
  void performLayout() {
    final previous = _previousSize;
    _previousSize = size;

    final hasValidSize = !size.isEmpty;
    final sizeChanged =
        previous != null && previous != size && !previous.isEmpty && hasValidSize;

    // Capture the top-visible row BEFORE layout so we can preserve reading position
    // across BOTH viewport resizes (keyboard) AND dynamic item height reflows
    // (async image loads, message edits, withdrawals).
    final (RenderBox, double)? anchor =
        (preserveReadingPosition && hasValidSize)
        ? _topRow(sizeChanged ? previous.height : size.height)
        : null;

    if (preserveReadingPosition && sizeChanged) {
      offset.correctBy(previous.height - size.height);
    }

    super.performLayout();

    // 1. Preserve top-visible reading row across viewport resize or item reflow.
    if (anchor != null && anchor.$1.attached) {
      final row = anchor.$1;
      final list = row.parent;
      if (list is ChatReadingRenderSliver &&
          list.parent is RenderSliverPadding) {
        final (top, _) = _rowEdges(
          list.parent! as RenderSliverPadding,
          list,
          row,
          size.height,
        );
        final correction = anchor.$2 - top;
        if (correction.abs() > 0.1) {
          offset.correctBy(correction);
          super.performLayout();
        }
      }
    }

    // 2. Short-list top alignment: when there is no negative sliver (center == firstChild)
    //    and total content is shorter than the viewport, apply a continuous top-alignment
    //    translation equal to `size.height - totalExtent` so 1–3 message chats start at the
    //    TOP of the viewport and bounce smoothly 1:1 with drag gestures without snapping.
    if (alignShortListToTop &&
        !preserveReadingPosition &&
        hasValidSize &&
        axisDirection == AxisDirection.up &&
        identical(firstChild, center)) {
      final totalExtent = _totalContentExtent();
      if (totalExtent > 0 && totalExtent < size.height) {
        _shortListTopOffset = size.height - totalExtent;
      } else {
        _shortListTopOffset = 0;
      }
    } else {
      _shortListTopOffset = 0;
    }
  }

  double _shortListTopOffset = 0;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shortListTopOffset > 0.5) {
      // In `AxisDirection.up` (reverse: true), shifting paint upward by `-topPush`
      // aligns short content cleanly to the top edge of the viewport.
      super.paint(context, offset.translate(0, -_shortListTopOffset));
    } else {
      super.paint(context, offset);
    }
  }

  @override
  void applyPaintTransform(RenderSliver child, Matrix4 transform) {
    if (_shortListTopOffset > 0.5) {
      transform.translateByDouble(0.0, -_shortListTopOffset, 0.0, 1.0);
    }
    super.applyPaintTransform(child, transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_shortListTopOffset > 0.5) {
      return super.hitTestChildren(
        result,
        position: position.translate(0, _shortListTopOffset),
      );
    }
    return super.hitTestChildren(result, position: position);
  }
}
