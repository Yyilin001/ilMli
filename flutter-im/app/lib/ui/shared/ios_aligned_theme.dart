import 'package:material_ui/material_ui.dart';

const kImGreen = Color(0xFF147D64);
const kImInk = Color(0xFF1D352E);
const kImMuted = Color(0xFF6B7B75);
const kImBg = Color(0xFFF3F6F5);

class IosAlignedCard extends StatelessWidget {
  const IosAlignedCard({super.key, 
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE7ECE9)),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
