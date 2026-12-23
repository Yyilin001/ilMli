import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Renders an image with a GPU GLSL progressive pixel reveal shader when
/// `progress < 1.0`, and zero-overhead crisp rendering once `progress >= 0.999`.
class ProgressivePixelReveal extends StatefulWidget {
  const ProgressivePixelReveal({
    super.key,
    required this.progress,
    required this.child,
    this.shaderImage,
  });

  /// Normalized reveal progress in `[0.0, 1.0]`.
  final double progress;

  /// Crisp fallback / completed child widget rendered when `progress >= 0.999`
  /// or while the fragment program is still warming up.
  final Widget child;

  /// Optional decoded `ui.Image` passed directly to the GLSL `sampler2D` uniform.
  final ui.Image? shaderImage;

  static Future<ui.FragmentProgram?>? _cachedProgramFuture;

  static Future<ui.FragmentProgram?> loadProgram() {
    return _cachedProgramFuture ??= ui.FragmentProgram.fromAsset(
      'packages/im_progressive_reveal/shaders/progressive_pixel_reveal.frag',
    ).then<ui.FragmentProgram?>((p) => p, onError: (_) => null);
  }

  @override
  State<ProgressivePixelReveal> createState() => _ProgressivePixelRevealState();
}

class _ProgressivePixelRevealState extends State<ProgressivePixelReveal> {
  ui.FragmentProgram? _program;

  @override
  void initState() {
    super.initState();
    _ensureProgramLoaded();
  }

  Future<void> _ensureProgramLoaded() async {
    if (widget.progress >= 0.999 || widget.shaderImage == null) {
      return;
    }
    final program = await ProgressivePixelReveal.loadProgram();
    if (mounted && program != null) {
      setState(() => _program = program);
    }
  }

  @override
  void didUpdateWidget(covariant ProgressivePixelReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_program == null &&
        widget.progress < 0.999 &&
        widget.shaderImage != null) {
      _ensureProgramLoaded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress.clamp(0.0, 1.0);
    if (progress >= 0.999) {
      return widget.child;
    }

    final program = _program;
    final image = widget.shaderImage;
    if (program != null && image != null) {
      return CustomPaint(
        painter: _ProgressiveRevealShaderPainter(
          program: program,
          image: image,
          progress: progress,
        ),
        child: const SizedBox.expand(),
      );
    }

    // Graceful deterministic fallback before shader warmup completes.
    return Opacity(
      opacity: (0.45 + 0.55 * progress).clamp(0.0, 1.0),
      child: widget.child,
    );
  }
}

final class _ProgressiveRevealShaderPainter extends CustomPainter {
  _ProgressiveRevealShaderPainter({
    required this.program,
    required this.image,
    required this.progress,
  });

  final ui.FragmentProgram program;
  final ui.Image image;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, image.width.toDouble())
      ..setFloat(3, image.height.toDouble())
      ..setFloat(4, progress)
      ..setImageSampler(0, image);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _ProgressiveRevealShaderPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.image != image;
  }
}
