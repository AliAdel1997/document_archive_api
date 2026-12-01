import 'package:flutter/material.dart';

/// حدود العرض اللي يتغير عندها شكل الشاشات بين الهاتف والتابلت والحاسبة.
class Breakpoints {
  Breakpoints._();

  /// أقل من هذا العرض = هاتف عمودي.
  static const double compact = 600;

  /// أقل من هذا العرض نخفي أزرار الشريط العلوي داخل قائمة.
  static const double appBarActions = 760;

  /// أقل من هذا العرض حقول النموذج تنرتب وحدة تحت الثانية بدل جنب بعض.
  static const double fieldPair = 520;
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// هاتف عمودي (أو نافذة ضيقة).
  bool get isCompact => screenWidth < Breakpoints.compact;
}

/// يرتب الحقول جنب بعض بالشاشات العريضة، ووحدة تحت الثانية بالضيقة.
/// كل حقل ياخذ حصة متساوية من العرض مثل Expanded.
class ResponsiveFieldRow extends StatelessWidget {
  const ResponsiveFieldRow({
    super.key,
    required this.children,
    this.spacing = 12,
    this.breakpoint = Breakpoints.fieldPair,
  });

  final List<Widget> children;
  final double spacing;

  /// العرض المتاح اللي تحته تتحول الحقول إلى عمود.
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                children[i],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }
}
