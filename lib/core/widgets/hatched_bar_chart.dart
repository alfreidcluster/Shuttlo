import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/currency_formatter.dart';

class DailyCashflowBar {
  const DailyCashflowBar({
    required this.dayLabel,
    required this.dateLabel,
    required this.income,
    required this.expense,
    this.isToday = false,
  });

  final String dayLabel;
  final String dateLabel;
  final int income;
  final int expense;
  final bool isToday;
}

class HatchedBarChart extends StatefulWidget {
  const HatchedBarChart({
    super.key,
    required this.bars,
  });

  final List<DailyCashflowBar> bars;

  @override
  State<HatchedBarChart> createState() => _HatchedBarChartState();
}

class _HatchedBarChartState extends State<HatchedBarChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.bars.isEmpty) {
      return const SizedBox(height: 150);
    }

    final maxVal = widget.bars.fold<int>(
      100000,
      (prev, bar) => math.max(prev, math.max(bar.income, bar.expense)),
    );

    final activeIdx = _selectedIndex ??
        widget.bars.indexWhere((element) => element.isToday);
    final selectedBar = (activeIdx >= 0 && activeIdx < widget.bars.length)
        ? widget.bars[activeIdx]
        : widget.bars.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primaryActiveBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  selectedBar.dateLabel,
                  style: AppTypography.bodyCaption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '+${CurrencyFormatter.formatCompact(selectedBar.income)}',
                        style: AppTypography.bodyCaption.copyWith(
                          color: AppColors.lunasText,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '-${CurrencyFormatter.formatCompact(selectedBar.expense)}',
                        style: AppTypography.bodyCaption.copyWith(
                          color: AppColors.belumText,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTypography.tabularFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 136,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(widget.bars.length, (index) {
              final bar = widget.bars[index];
              final isSelected = index == activeIdx;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selectedIndex = index),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: CustomPaint(
                          painter: _CapsulePairPainter(
                            incomeRatio: (bar.income / maxVal).clamp(0.0, 1.0),
                            expenseRatio:
                                (bar.expense / maxVal).clamp(0.0, 1.0),
                            isSelected: isSelected,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          bar.dayLabel,
                          style: AppTypography.bodyCaption.copyWith(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textMuted,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 12),
        const Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            _LegendDot(
              color: AppColors.primary,
              hatched: false,
              label: 'Pemasukan',
            ),
            _LegendDot(
              color: Color(0xFFDC2626),
              hatched: true,
              label: 'Pengeluaran',
            ),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.hatched,
    required this.label,
  });

  final Color color;
  final bool hatched;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(14, 14),
          painter: _MiniSwatchPainter(color: color, hatched: hatched),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTypography.bodyCaption.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _MiniSwatchPainter extends CustomPainter {
  const _MiniSwatchPainter({required this.color, required this.hatched});

  final Color color;
  final bool hatched;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));

    if (!hatched) {
      canvas.drawRRect(rrect, Paint()..color = color);
      return;
    }

    canvas.drawRRect(
      rrect,
      Paint()..color = const Color(0xFFFEE2E2),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    final hatchPaint = Paint()
      ..color = color.withValues(alpha: 0.75)
      ..strokeWidth = 1.6;
    for (double x = -size.height; x < size.width + size.height; x += 4.5) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        hatchPaint,
      );
    }
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFFCA5A5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniSwatchPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.hatched != hatched;
}

class _CapsulePairPainter extends CustomPainter {
  const _CapsulePairPainter({
    required this.incomeRatio,
    required this.expenseRatio,
    required this.isSelected,
  });

  final double incomeRatio;
  final double expenseRatio;
  final bool isSelected;

  @override
  void paint(Canvas canvas, Size size) {
    const barWidth = 11.0;
    const gap = 4.0;
    final totalWidth = barWidth * 2 + gap;
    final startX = (size.width - totalWidth) / 2;

    // Background tracks
    final trackPaint = Paint()..color = AppColors.slotEmpty;
    final trackRadius = const Radius.circular(999);

    final incomeTrack = RRect.fromRectAndRadius(
      Rect.fromLTWH(startX, 0, barWidth, size.height),
      trackRadius,
    );
    final expenseTrack = RRect.fromRectAndRadius(
      Rect.fromLTWH(startX + barWidth + gap, 0, barWidth, size.height),
      trackRadius,
    );
    canvas.drawRRect(incomeTrack, trackPaint);
    canvas.drawRRect(expenseTrack, trackPaint);

    // Solid emerald income capsule
    final incomeHeight =
        incomeRatio <= 0 ? 8.0 : math.max(12.0, size.height * incomeRatio);
    final incomeRect = Rect.fromLTWH(
      startX,
      size.height - incomeHeight,
      barWidth,
      incomeHeight,
    );
    final incomeRRect = RRect.fromRectAndRadius(incomeRect, trackRadius);
    canvas.drawRRect(
      incomeRRect,
      Paint()
        ..color = incomeRatio <= 0
            ? AppColors.borderDashed.withValues(alpha: 0.6)
            : (isSelected ? AppColors.primaryPressed : AppColors.primary),
    );

    // 45-degree diagonal hatched red/coral expense capsule
    final expenseHeight =
        expenseRatio <= 0 ? 18.0 : math.max(14.0, size.height * expenseRatio);
    final expenseRect = Rect.fromLTWH(
      startX + barWidth + gap,
      size.height - expenseHeight,
      barWidth,
      expenseHeight,
    );
    final expenseRRect = RRect.fromRectAndRadius(expenseRect, trackRadius);

    canvas.drawRRect(
      expenseRRect,
      Paint()..color = const Color(0xFFFEE2E2),
    );

    canvas.save();
    canvas.clipRRect(expenseRRect);
    final hatchPaint = Paint()
      ..color = const Color(0xFFDC2626)
          .withValues(alpha: expenseRatio <= 0 ? 0.35 : 0.75)
      ..strokeWidth = 1.6;
    for (double y = expenseRect.top - barWidth;
        y < expenseRect.bottom + barWidth;
        y += 5.0) {
      canvas.drawLine(
        Offset(expenseRect.left - 2, y + barWidth + 2),
        Offset(expenseRect.right + 2, y - 2),
        hatchPaint,
      );
    }
    canvas.restore();

    canvas.drawRRect(
      expenseRRect,
      Paint()
        ..color = const Color(0xFFFCA5A5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _CapsulePairPainter oldDelegate) =>
      oldDelegate.incomeRatio != incomeRatio ||
      oldDelegate.expenseRatio != expenseRatio ||
      oldDelegate.isSelected != isSelected;
}
