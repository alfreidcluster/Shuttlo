import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

enum PaymentStatus {
  lunas('Lunas'),
  dp('DP'),
  belumBayar('Belum Bayar');

  const PaymentStatus(this.label);
  final String label;

  static PaymentStatus fromString(String value) {
    switch (value) {
      case 'Lunas':
        return PaymentStatus.lunas;
      case 'DP':
        return PaymentStatus.dp;
      case 'Belum Bayar':
      default:
        return PaymentStatus.belumBayar;
    }
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.status,
    this.large = false,
  });

  final PaymentStatus status;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      PaymentStatus.lunas => (AppColors.lunasBg, AppColors.lunasText),
      PaymentStatus.dp => (AppColors.dpBg, AppColors.dpText),
      PaymentStatus.belumBayar => (AppColors.belumBg, AppColors.belumText),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 14 : 10,
        vertical: large ? 6 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        status.label,
        style: AppTypography.labelBadge.copyWith(
          color: fg,
          fontSize: large ? 13 : 11,
        ),
      ),
    );
  }
}
