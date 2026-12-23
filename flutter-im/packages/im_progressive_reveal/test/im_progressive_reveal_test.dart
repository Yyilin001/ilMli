import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:im_progressive_reveal/im_progressive_reveal.dart';

void main() {
  test('TwoStageRevealProgressMath matches Swift stage-1 cap and monotonicity', () {
    const start = TwoStageRevealProgressMath.initialProgress;
    expect(start, 0.08);

    final p0 = TwoStageRevealProgressMath.stage1ByteProgress(
      receivedBytes: 0,
      expectedBytes: 1000,
      previous: start,
    );
    final p50 = TwoStageRevealProgressMath.stage1ByteProgress(
      receivedBytes: 500,
      expectedBytes: 1000,
      previous: p0,
    );
    final pBack = TwoStageRevealProgressMath.stage1ByteProgress(
      receivedBytes: 200,
      expectedBytes: 1000,
      previous: p50,
    );
    final p100 = TwoStageRevealProgressMath.stage1ByteProgress(
      receivedBytes: 1000,
      expectedBytes: 1000,
      previous: pBack,
    );

    expect(p0, closeTo(0.08, 0.0001));
    expect(p50, closeTo(0.18, 0.0001));
    expect(pBack, p50);
    expect(p100, closeTo(0.28, 0.0001));

    final chunked = TwoStageRevealProgressMath.stage1ByteProgress(
      receivedBytes: 400000,
      expectedBytes: 0,
      previous: start,
    );
    expect(chunked, greaterThan(start));
    expect(chunked, lessThanOrEqualTo(0.28));

    final asym = TwoStageRevealProgressMath.stage1AsymptoticProgress(
      elapsedSeconds: 10,
      previous: start,
    );
    expect(asym, lessThanOrEqualTo(0.27));

    expect(
      TwoStageRevealProgressMath.stage2FinishDurationSeconds(
        const Duration(milliseconds: 80),
      ),
      0.42,
    );
    expect(
      TwoStageRevealProgressMath.stage2FinishDurationSeconds(
        const Duration(milliseconds: 400),
      ),
      0.68,
    );
  });

  test('MonotonicRevealTracker never regresses or reactivates after completion', () {
    final tracker = MonotonicRevealTracker();
    expect(tracker.isCompleted('m1'), isFalse);
    expect(tracker.recordProgress('m1', 0.42), 0.42);
    expect(tracker.recordProgress('m1', 0.10), 0.42);
    expect(tracker.recordProgress('m1', 1.0), 1.0);
    expect(tracker.isCompleted('m1'), isTrue);
    expect(tracker.recordProgress('m1', 0.15), 1.0);
  });

  testWidgets('ProgressivePixelReveal renders child cleanly at progress 0.2 and 1.0', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ProgressivePixelReveal(
          progress: 0.2,
          child: Text('preview'),
        ),
      ),
    );
    expect(find.text('preview'), findsOneWidget);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ProgressivePixelReveal(
          progress: 1.0,
          child: Text('crisp'),
        ),
      ),
    );
    expect(find.text('crisp'), findsOneWidget);
  });
}
