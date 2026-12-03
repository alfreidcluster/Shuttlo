import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../providers/database_provider.dart';
import '../finance/finance_screen.dart';
import '../home/home_screen.dart';
import '../more/more_screen.dart';
import '../schedule/schedule_screen.dart';
import '../schedule/widgets/booking_detail_sheet.dart';
import '../schedule/widgets/booking_form_sheet.dart';

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  static const _screens = <Widget>[
    HomeScreen(),
    ScheduleScreen(),
    FinanceScreen(),
    MoreScreen(),
  ];

  Future<void> _openNewBooking(BuildContext context) async {
    final created = await showBookingFormSheet(context);
    if (created != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Booking ${created.receiptCode} (${created.customerName}) tersimpan.',
          ),
          action: SnackBarAction(
            label: 'Lihat Nota',
            textColor: AppColors.onHeroSecondary,
            onPressed: () {
              showBookingDetailSheet(context, created);
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeIndex = ref.watch(selectedTabProvider);
    final showBookingFab = activeIndex == 0 || activeIndex == 1;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: IndexedStack(
        index: activeIndex,
        children: _screens,
      ),
      floatingActionButton: showBookingFab
          ? _BookingPillFab(onTap: () => _openNewBooking(context))
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(
            top: BorderSide(color: AppColors.borderSubtle, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                _NavTabItem(
                  label: 'Beranda',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  selected: activeIndex == 0,
                  onTap: () => ref.read(selectedTabProvider.notifier).setTab(0),
                ),
                _NavTabItem(
                  label: 'Jadwal',
                  icon: Icons.calendar_month_outlined,
                  activeIcon: Icons.calendar_month_rounded,
                  selected: activeIndex == 1,
                  onTap: () => ref.read(selectedTabProvider.notifier).setTab(1),
                ),
                _NavTabItem(
                  label: 'Kas',
                  icon: Icons.account_balance_wallet_outlined,
                  activeIcon: Icons.account_balance_wallet_rounded,
                  selected: activeIndex == 2,
                  onTap: () => ref.read(selectedTabProvider.notifier).setTab(2),
                ),
                _NavTabItem(
                  label: 'Lainnya',
                  icon: Icons.grid_view_outlined,
                  activeIcon: Icons.grid_view_rounded,
                  selected: activeIndex == 3,
                  onTap: () => ref.read(selectedTabProvider.notifier).setTab(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BookingPillFab extends StatelessWidget {
  const _BookingPillFab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return Tooltip(
      message: 'Booking Baru',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: Ink(
            height: 50,
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: radius,
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Booking',
                      style: AppTypography.bodyDefault.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textMuted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? activeIcon : icon,
                color: color,
                size: 22,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: AppTypography.labelBadge.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
