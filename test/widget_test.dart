import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shuttlo/core/widgets/status_badge.dart';

void main() {
  testWidgets('StatusBadge renders all payment states', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              StatusBadge(status: PaymentStatus.lunas),
              StatusBadge(status: PaymentStatus.dp),
              StatusBadge(status: PaymentStatus.belumBayar),
            ],
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();

    expect(find.text('Lunas'), findsOneWidget);
    expect(find.text('DP'), findsOneWidget);
    expect(find.text('Belum Bayar'), findsOneWidget);
  });
}
