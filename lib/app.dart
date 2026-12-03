import 'package:material_ui/material_ui.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/shell/main_shell.dart';

class ShuttloApp extends StatelessWidget {
  const ShuttloApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shuttlo — Manajemen GOR Badminton',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <= 500) {
              return child;
            }
            return ColoredBox(
              color: AppColors.canvas,
              child: Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 430),
                  decoration: const BoxDecoration(
                    color: AppColors.canvas,
                    border: Border.symmetric(
                      vertical: BorderSide(
                        color: AppColors.borderSubtle,
                        width: 1,
                      ),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: child,
                ),
              ),
            );
          },
        );
      },
      home: const MainShell(),
    );
  }
}
