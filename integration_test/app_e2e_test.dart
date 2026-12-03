import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shuttlo/app.dart';
import 'package:shuttlo/core/utils/currency_formatter.dart';
import 'package:shuttlo/core/utils/date_formatter.dart';
import 'package:shuttlo/core/widgets/hatched_bar_chart.dart';
import 'package:shuttlo/features/schedule/widgets/booking_detail_sheet.dart';
import 'package:shuttlo/features/schedule/widgets/booking_form_sheet.dart';
import 'package:shuttlo/providers/database_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Full Shuttlo E2E QA on real Android SQLite', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);

    final recordedErrors = <FlutterErrorDetails>[];
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      recordedErrors.add(details);
      originalOnError?.call(details);
    };
    addTearDown(() {
      FlutterError.onError = originalOnError;
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: ShuttloApp(),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle(const Duration(seconds: 1));

    void clearSnackBars() {
      final scaffolds = find.byType(Scaffold);
      if (scaffolds.evaluate().isNotEmpty) {
        ScaffoldMessenger.maybeOf(tester.element(scaffolds.first))
            ?.clearSnackBars();
      }
    }

    Future<void> selectStartHour(int hour) async {
      final dropdown = find.byType(DropdownButtonFormField<int>).first;
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      final targetLabel = AppDateFormatter.formatHour(hour);
      final menuScroll = find.byType(Scrollable).last;
      final item = find.descendant(
        of: menuScroll,
        matching: find.text(targetLabel),
      );
      await tester.scrollUntilVisible(
        item,
        120,
        scrollable: menuScroll,
      );
      await tester.tap(item.last);
      await tester.pumpAndSettle();
    }

    // ------------------------------------------------------------------
    // 1. Verify Fresh Install State
    // ------------------------------------------------------------------
    expect(find.text('Shuttlo'), findsOneWidget);
    expect(find.text('Rp 0'), findsWidgets);
    expect(find.text('0/2 Terisi'), findsOneWidget);
    expect(find.text('07:00 – 22:00'), findsOneWidget);
    expect(find.text('0 Nota'), findsOneWidget);
    expect(find.text('Lap 1'), findsOneWidget);
    expect(find.text('Lap 2'), findsOneWidget);
    expect(find.textContaining('Belum ada booking hari ini.'), findsOneWidget);

    // ------------------------------------------------------------------
    // 2. Booking Baru Validation, Near-Closing Cap, 3 Bookings & Anti-Bentrok
    // ------------------------------------------------------------------
    final now = DateTime.now();
    // Ensure chosen hours stay inside 07:00..22:00 for daytime QA runs
    final activeHour = now.hour.clamp(9, 17);
    final pastHour = (activeHour - 2).clamp(7, activeHour - 1);
    final upcomingHour = (activeHour + 3).clamp(activeHour + 2, 20);

    // 2a. Form validation (empty name + invalid phone) and closing-time duration cap
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    expect(find.text('Booking Baru'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '123',
    );
    final saveBookingBtn = find.text('Simpan Booking');
    await tester.ensureVisible(saveBookingBtn);
    await tester.tap(saveBookingBtn);
    await tester.pumpAndSettle();
    expect(find.text('Nama pemesan wajib diisi'), findsOneWidget);
    expect(find.text('Masukkan nomor WhatsApp yang valid'), findsOneWidget);

    // Check near closing time (21:00 -> max duration is 1 Jam before 22:00)
    await selectStartHour(21);
    expect(find.text('1 Jam'), findsOneWidget);
    expect(find.text('2 Jam'), findsNothing);

    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    // 2b. Create Booking 1: Past slot on Lap 1 with DP 50% (Rp 40.000 / Rp 80.000)
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pemesan *'),
      'Budi Pagi',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081211110001',
    );
    await selectStartHour(pastHour);
    await tester.tap(find.text('1 Jam'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('DP 50%'));
    await tester.tap(find.text('DP 50%'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan Booking'));
    await tester.tap(find.text('Simpan Booking'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    // 2c. Create Booking 2: Active slot overlapping current time on Lap 1 with Belum Bayar (Rp 0 / Rp 160.000)
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pemesan *'),
      'Andi Aktif',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081211110002',
    );
    await selectStartHour(activeHour);
    final belumBayarChip = find
        .descendant(
          of: find.byType(BookingFormSheet),
          matching: find.text('Belum Bayar'),
        )
        .first;
    await tester.ensureVisible(belumBayarChip);
    await tester.tap(belumBayarChip);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Catatan (opsional)'),
      'Tambah 1 slop kok',
    );
    await tester.ensureVisible(find.text('Simpan Booking'));
    await tester.tap(find.text('Simpan Booking'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    // 2d. Create Booking 3: Upcoming slot on Lap 2 with Lunas (Rp 160.000 / Rp 160.000)
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pemesan *'),
      'Citra Sore',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081211110003',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(BookingFormSheet),
        matching: find.text('Lap 2'),
      ),
    );
    await tester.pumpAndSettle();
    await selectStartHour(upcomingHour);
    await tester.ensureVisible(find.text('Bayar Lunas'));
    await tester.tap(find.text('Bayar Lunas'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan Booking'));
    await tester.tap(find.text('Simpan Booking'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    // 2e. Attempt overlapping booking on Lap 1 at activeHour -> must be blocked
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pemesan *'),
      'Dewi Bentrok',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081211110004',
    );
    await selectStartHour(activeHour);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Jadwal bentrok dengan Andi Aktif'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byTooltip('Tutup'));
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    // ------------------------------------------------------------------
    // 3. Verify Real-Time Occupancy, Filters & 1-Tap Tandai Lunas on Beranda
    // ------------------------------------------------------------------
    // Income so far: Budi DP 40.000 + Andi 0 + Citra Lunas 160.000 = Rp 200.000
    expect(find.text('Rp 200.000'), findsWidgets);
    expect(find.text('1/2 Terisi'), findsOneWidget);
    expect(find.text('Dipakai'), findsOneWidget);
    expect(
      find.text('s/d ${AppDateFormatter.formatHour(activeHour + 2)}'),
      findsOneWidget,
    );
    expect(find.text('Kosong'), findsOneWidget);
    expect(
      find.text('Berikut: ${AppDateFormatter.formatHour(upcomingHour)}'),
      findsOneWidget,
    );
    expect(find.text('Hari Ini (3)'), findsOneWidget);
    expect(find.text('Belum Lunas (2)'), findsOneWidget);
    expect(find.text('2 Nota'), findsOneWidget);
    expect(find.text('Main'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);

    // Filter to Belum Lunas -> should show Budi Pagi & Andi Aktif, hide Citra Sore
    await tester.tap(find.text('Belum Lunas (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Budi Pagi'), findsOneWidget);
    expect(find.text('Andi Aktif'), findsOneWidget);
    expect(find.text('Citra Sore'), findsNothing);

    // 1-tap Tandai Lunas on Budi Pagi (past Selesai booking)
    await tester.tap(find.text('Tandai Lunas').first);
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    // Income becomes 240.000 (80k + 0 + 160k), Belum Lunas drops to 1 Nota
    expect(find.text('Rp 240.000'), findsWidgets);
    expect(find.text('1 Nota'), findsOneWidget);
    expect(find.text('Belum Lunas (1)'), findsOneWidget);
    expect(find.text('Budi Pagi'), findsNothing);

    await tester.tap(find.text('Hari Ini (3)'));
    await tester.pumpAndSettle();

    // ------------------------------------------------------------------
    // 4. Nota & Bayar: Cicil / DP, Edit (incl. clear notes), Tandai Lunas, Cancel & Share/WA
    // ------------------------------------------------------------------
    await tester.ensureVisible(find.text('Andi Aktif'));
    await tester.tap(find.text('Andi Aktif'));
    await tester.pumpAndSettle();
    expect(find.text('Nota & Bayar'), findsOneWidget);
    expect(find.text('Tambah 1 slop kok'), findsOneWidget);

    // Test Cicil / DP (+ Rp 60.000)
    await tester.ensureVisible(find.text('Cicil / DP'));
    await tester.tap(find.text('Cicil / DP'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Pembayaran'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nominal Tambahan (Rp)'),
      '60000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 60.000'), findsOneWidget);
    expect(find.text('Rp 100.000'), findsOneWidget);

    // Edit booking and clear notes to verify Booking.copyWith(clearNotes: true)
    await tester.ensureVisible(find.byTooltip('Ubah Booking'));
    await tester.tap(find.byTooltip('Ubah Booking'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Catatan (opsional)'),
      '',
    );
    await tester.ensureVisible(find.text('Simpan Perubahan'));
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah 1 slop kok'), findsNothing);

    // Mark Andi Aktif as Lunas inside Nota & Bayar
    final detailPayBtn = find.descendant(
      of: find.byType(BookingDetailSheet),
      matching: find.text('Tandai Lunas'),
    );
    await tester.ensureVisible(detailPayBtn);
    await tester.tap(detailPayBtn);
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    expect(find.text('Kirim Nota WhatsApp'), findsOneWidget);
    expect(find.text('Bagikan / Simpan Nota'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Tutup'));
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    // Verify total income on Beranda is now Rp 400.000 (80k + 160k + 160k) & 0 Nota unpaid
    expect(find.text('Rp 400.000'), findsWidgets);
    expect(find.text('0 Nota'), findsOneWidget);

    // Create & cancel a temporary 4th booking on Lap 2 to test cancellation
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pemesan *'),
      'Booking Batal',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081299990000',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(BookingFormSheet),
        matching: find.text('Lap 2'),
      ),
    );
    await tester.pumpAndSettle();
    await selectStartHour(pastHour);
    await tester.tap(find.text('1 Jam'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan Booking'));
    await tester.tap(find.text('Simpan Booking'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Booking Batal'));
    await tester.tap(find.text('Booking Batal'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Batalkan Booking'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Batalkan'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();
    expect(find.text('Booking Batal'), findsNothing);

    // ------------------------------------------------------------------
    // 5. Kas & Keuangan: Multiple Expenses, Delete, Math Consistency, Chart Tap & Month Switch
    // ------------------------------------------------------------------
    await tester.tap(find.text('Lihat Kas →'));
    await tester.pumpAndSettle();
    expect(find.text('Kas & Keuangan'), findsOneWidget);
    expect(find.text('Rp 400.000'), findsWidgets); // Total Masuk & Kas Bersih

    // Expense 1: Listrik Rp 120.000
    await tester.tap(find.text('Pengeluaran').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nominal Pengeluaran (Rp) *'),
      '120000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Keterangan *'),
      'Token listrik utama',
    );
    await tester.ensureVisible(find.text('Simpan Pengeluaran'));
    await tester.tap(find.text('Simpan Pengeluaran'));
    await tester.pumpAndSettle();

    // Expense 2: Operasional/Kok Rp 80.000
    await tester.tap(find.text('Pengeluaran').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Operasional/Kok'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nominal Pengeluaran (Rp) *'),
      '80000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Keterangan *'),
      'Beli 2 slop kok',
    );
    await tester.ensureVisible(find.text('Simpan Pengeluaran'));
    await tester.tap(find.text('Simpan Pengeluaran'));
    await tester.pumpAndSettle();

    // Delete Expense 2 -> Total Keluar = 120.000, Kas Bersih = 280.000
    await tester.ensureVisible(find.text('Beli 2 slop kok'));
    final deleteExpenseBtns = find.byTooltip('Hapus');
    await tester.tap(deleteExpenseBtns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();

    expect(find.text('Beli 2 slop kok'), findsNothing);
    expect(find.text('Token listrik utama'), findsOneWidget);
    expect(find.text('Rp 280.000'), findsOneWidget); // Kas Bersih == 400k - 120k
    expect(find.text('Rp 400.000'), findsOneWidget); // Total Masuk
    expect(find.text('Rp 120.000'), findsOneWidget); // Total Keluar

    // Tap bars in 7-day chart & switch months < / >
    final chart = find.byType(HatchedBarChart);
    await tester.ensureVisible(chart);
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(30, 80));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Bulan sebelumnya'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 0'), findsWidgets);
    await tester.tap(find.byTooltip('Bulan berikutnya'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 280.000'), findsOneWidget);

    // ------------------------------------------------------------------
    // 6. Direktori Pelanggan (5+ customers, preview cap, search by name/phone, edit, delete)
    // ------------------------------------------------------------------
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();

    Future<void> addCustomerFromSheet(String name, String phone) async {
      await tester.tap(find.text('Tambah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Pelanggan *'),
        name,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
        phone,
      );
      await tester.ensureVisible(find.text('Simpan Pelanggan'));
      await tester.tap(find.text('Simpan Pelanggan'));
      await tester.pumpAndSettle();
    }

    // We already have 4 customers from bookings (including Booking Batal). Add 2 more -> 6 total
    await addCustomerFromSheet('Dian Permata', '081322220005');
    await addCustomerFromSheet('Eko Nugroho', '081322220006');

    expect(find.text('6'), findsOneWidget);
    expect(find.byTooltip('Chat WhatsApp'), findsNWidgets(3));
    expect(find.text('Lihat Semua Pelanggan →'), findsOneWidget);

    await tester.tap(find.text('Lihat Semua Pelanggan →'));
    await tester.pumpAndSettle();

    // Search by name & by phone
    await tester.enterText(find.byType(TextField), 'Dian');
    await tester.pumpAndSettle();
    expect(find.text('Dian Permata'), findsOneWidget);
    expect(find.text('Eko Nugroho'), findsNothing);

    await tester.enterText(find.byType(TextField), '81322220006');
    await tester.pumpAndSettle();
    expect(find.text('Eko Nugroho'), findsOneWidget);
    expect(find.text('Dian Permata'), findsNothing);

    await tester.tap(find.byTooltip('Hapus pencarian'));
    await tester.pumpAndSettle();

    // Edit Eko Nugroho + verify duplicate phone error guard
    await tester.tap(find.byTooltip('Opsi Eko Nugroho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081322220005', // Dian Permata's phone
    );
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Nomor WhatsApp sudah terdaftar pada pelanggan lain.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081322220006',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pelanggan *'),
      'Eko Nugroho VIP',
    );
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Eko Nugroho VIP'), findsOneWidget);

    // Delete Booking Batal's auto-created customer
    await tester.tap(find.byTooltip('Opsi Booking Batal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Hapus'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();
    expect(find.text('Booking Batal'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('5'), findsOneWidget);

    // ------------------------------------------------------------------
    // 7. Pengaturan GOR: Profil, Tarif Default, Kelola Lapangan & Jam Operasional
    // ------------------------------------------------------------------
    final moreList = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Jam Operasional'),
      250,
      scrollable: moreList,
    );

    // 7a. Profil GOR & Nota
    await tester.tap(find.text('Profil GOR & Nota'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama GOR *'),
      'GOR Juara Smash',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Info Transfer / Rekening (Opsional)'),
      'BCA 8899001122 a.n. GOR Juara',
    );
    await tester.ensureVisible(find.text('Simpan Profil'));
    await tester.tap(find.text('Simpan Profil'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();
    expect(find.text('GOR Juara Smash'), findsOneWidget);

    // 7b. Tarif Sewa Default
    await tester.tap(find.text('Tarif Sewa Default'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tarif per Jam (Rp)'),
      '90000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();
    expect(find.text('Rp 90.000 / jam'), findsOneWidget);

    // 7c. Kelola Lapangan: Add 3rd court with custom rate, edit, toggle booked court inactive, block 0 active
    await tester.tap(find.text('Kelola Lapangan'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Lapangan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tarif Khusus / Jam (Opsional)'),
      '120000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Lapangan 3'), findsOneWidget);
    expect(find.text('Rp 120.000 / jam (Khusus)'), findsOneWidget);

    // Edit Lapangan 3 -> Court VIP, 130000
    await tester.tap(find.byTooltip('Ubah Lapangan 3'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Lapangan *'),
      'Court VIP',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tarif Khusus / Jam (Opsional)'),
      '130000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Court VIP'), findsOneWidget);
    expect(find.text('Rp 130.000 / jam (Khusus)'), findsOneWidget);

    // Toggle Lapangan 2 inactive (has Citra Sore booking history)
    final switches = find.byType(Switch);
    expect(switches, findsNWidgets(2)); // Lap 1 & Lap 2 have bookings
    await tester.tap(switches.at(1));
    await tester.pumpAndSettle();
    expect(find.text('Nonaktif'), findsOneWidget);

    // Try deactivating Lapangan 1 while Court VIP is still active -> succeeds? Wait, keep Court VIP active,
    // first delete Court VIP (0 bookings), then try deactivating Lapangan 1 (last active) -> blocked!
    await tester.tap(find.byTooltip('Hapus Court VIP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Court VIP'), findsNothing);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text('Minimal harus ada 1 lapangan aktif.'), findsOneWidget);

    // Re-activate Lapangan 2 and re-add Court VIP for backup/restore test
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Lapangan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Lapangan *'),
      'Court VIP',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tarif Khusus / Jam (Opsional)'),
      '130000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    // 7d. Change Jam Operasional to 08:00 - 21:00
    await tester.tap(find.text('Jam Operasional'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    final openScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.descendant(of: openScroll, matching: find.text('08:00')),
      120,
      scrollable: openScroll,
    );
    await tester.tap(
      find.descendant(of: openScroll, matching: find.text('08:00')).last,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<int>).last);
    await tester.pumpAndSettle();
    final closeScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.descendant(of: closeScroll, matching: find.text('21:00')),
      -150,
      scrollable: closeScroll,
    );
    await tester.tap(
      find.descendant(of: closeScroll, matching: find.text('21:00')).last,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();
    expect(find.text('08:00 – 21:00'), findsOneWidget);

    // ------------------------------------------------------------------
    // 8. Backup JSON Export -> Reset Semua Data -> Restore JSON -> Verify Full Integrity
    // ------------------------------------------------------------------
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ShuttloApp)),
    );
    final backupRepo = container.read(backupRepositoryProvider);
    final exported = await backupRepo.exportBackupJson();
    final validated = backupRepo.validateBackupJson(exported.jsonString);

    await tester.scrollUntilVisible(
      find.text('Reset Semua Data'),
      250,
      scrollable: moreList,
    );
    await tester.drag(moreList, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset Semua Data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, Reset Data'));
    await tester.pumpAndSettle();
    clearSnackBars();
    await tester.pumpAndSettle();

    // Verify clean reset on Beranda
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 0'), findsWidgets);
    expect(find.text('0/3 Terisi'), findsOneWidget);
    expect(find.text('08:00 – 21:00'), findsOneWidget);

    // Restore from JSON snapshot into real SQLite and refresh Riverpod
    await backupRepo.restoreFromBackup(validated);
    container.read(dataVersionProvider.notifier).bump();
    await tester.pumpAndSettle();

    // Verify ALL bookings, income, courts, and operating hours returned identically
    expect(find.text('Rp 400.000'), findsWidgets);
    expect(find.text('1/3 Terisi'), findsOneWidget);
    expect(find.text('08:00 – 21:00'), findsOneWidget);
    expect(find.text('Hari Ini (3)'), findsOneWidget);
    expect(find.text('Court VIP'), findsOneWidget);

    // Verify Tab Kas & Pelanggan also restored cleanly
    await tester.tap(find.text('Kas'));
    await tester.pumpAndSettle();
    final kasList = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Kas Bersih Bulan Ini'),
      -250,
      scrollable: kasList,
    );
    expect(find.text('Rp 280.000'), findsOneWidget);
    await tester.ensureVisible(find.text('Token listrik utama'));
    expect(find.text('Token listrik utama'), findsOneWidget);

    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Direktori Pelanggan'),
      -250,
      scrollable: moreList,
    );
    await tester.drag(moreList, const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(find.text('5'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Jam Operasional'),
      250,
      scrollable: moreList,
    );
    expect(find.text('GOR Juara Smash'), findsOneWidget);
    expect(find.text('Rp 90.000 / jam'), findsOneWidget);
    expect(find.text('3 lapangan aktif'), findsOneWidget);

    // Verify Jadwal uses updated operating hours 08:00 - 20:00 and Court VIP custom rate
    await tester.tap(find.text('Jadwal'));
    await tester.pumpAndSettle();
    expect(find.text('Court VIP'), findsOneWidget);
    await tester.tap(find.text('Court VIP'));
    await tester.pumpAndSettle();
    expect(find.text('07:00'), findsNothing);

    await tester.tap(find.text('Kosong · + Pesan').first);
    await tester.pumpAndSettle();
    expect(
      CurrencyFormatter.parseDigits(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, 'Tarif / Jam (Rp)'),
            )
            .controller!
            .text,
      ),
      130000,
    );
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    // Ensure zero Flutter errors / RenderFlex overflows occurred during the entire E2E run
    expect(
      recordedErrors,
      isEmpty,
      reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'),
    );
  });
}
