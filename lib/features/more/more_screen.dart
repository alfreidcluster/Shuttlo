import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/phone_formatter.dart';
import '../../core/utils/platform_file_helper.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../core/widgets/bento_card.dart';
import '../../core/widgets/primary_pill_button.dart';
import '../../data/models/court.dart';
import '../../data/models/customer.dart';
import '../../providers/customer_provider.dart';
import '../../providers/database_provider.dart';
import 'customer_directory_screen.dart';
import 'widgets/customer_form_sheet.dart';

class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  bool _isBackingUp = false;
  bool _isSharing = false;
  bool _isRestoring = false;

  void _openCustomerDirectory() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CustomerDirectoryScreen()),
    );
  }

  Future<void> _editDefaultRate(int currentRate) async {
    final nextRate = await showDialog<int>(
      context: context,
      builder: (_) => _DefaultRateDialog(initialRate: currentRate),
    );

    if (nextRate != null && nextRate > 0) {
      await ref.read(defaultHourlyRateProvider.notifier).updateRate(nextRate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tarif default diperbarui ke ${CurrencyFormatter.format(nextRate)}/jam.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _editHallProfile(
    ({String hallName, String paymentInfo}) current,
  ) async {
    final updated =
        await showModalBottomSheet<({String hallName, String paymentInfo})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _HallProfileSheet(
            initialHallName: current.hallName,
            initialPaymentInfo: current.paymentInfo,
          ),
        );
    if (updated == null) return;

    await ref
        .read(hallProfileProvider.notifier)
        .updateProfile(
          hallName: updated.hallName,
          paymentInfo: updated.paymentInfo,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil GOR & Nota diperbarui.')),
      );
    }
  }

  Future<void> _exportBackup() async {
    setState(() => _isBackingUp = true);
    try {
      final backup = await ref
          .read(backupRepositoryProvider)
          .exportBackupJson();
      if (kIsWeb) {
        await downloadBackupFile(
          fileName: backup.fileName,
          jsonContent: backup.jsonString,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Cadangan berhasil diunduh: ${backup.fileName}'),
            ),
          );
        }
        return;
      }

      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Simpan Cadangan Shuttlo',
        fileName: backup.fileName,
        bytes: utf8.encode(backup.jsonString),
        mimeType: 'application/json',
      );
      if (savedUri != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cadangan berhasil disimpan: ${backup.fileName}'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal mencadangkan data: $e')));
      }
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  Future<void> _shareBackup() async {
    setState(() => _isSharing = true);
    try {
      final backup = await ref
          .read(backupRepositoryProvider)
          .exportBackupJson();
      if (kIsWeb) {
        final xFile = XFile.fromData(
          Uint8List.fromList(utf8.encode(backup.jsonString)),
          name: backup.fileName,
          mimeType: 'application/json',
        );
        try {
          final result = await SharePlus.instance.share(
            ShareParams(
              files: [xFile],
              subject: 'Cadangan Data Shuttlo',
              text: 'File cadangan data GOR Badminton Shuttlo (.json)',
              downloadFallbackEnabled: false,
            ),
          );
          if (result.status == ShareResultStatus.dismissed) return;
        } catch (_) {
          await downloadBackupFile(
            fileName: backup.fileName,
            jsonContent: backup.jsonString,
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Browser tidak mendukung berbagi langsung, file diunduh: ${backup.fileName}',
                ),
              ),
            );
          }
        }
        return;
      }

      final tempPath = await createTempBackupFilePath(
        fileName: backup.fileName,
        jsonContent: backup.jsonString,
      );
      if (tempPath == null) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(tempPath)],
          subject: 'Cadangan Data Shuttlo',
          text: 'File cadangan data GOR Badminton Shuttlo (.json)',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan cadangan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _restoreBackup() async {
    setState(() => _isRestoring = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Pilih File Cadangan Shuttlo (.json)',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final rawJson = utf8.decode(bytes);
      final repo = ref.read(backupRepositoryProvider);
      final data = repo.validateBackupJson(rawJson);

      final bookingsCount = (data['bookings'] as List).length;
      final customersCount = (data['customers'] as List).length;
      final expensesCount = (data['expenses'] as List).length;

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pulihkan Data?'),
          content: Text(
            'Data saat ini akan diganti dengan cadangan:\n'
            '• $bookingsCount booking\n'
            '• $customersCount pelanggan\n'
            '• $expensesCount pengeluaran\n\n'
            'Lanjutkan pemulihan?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Ya, Pulihkan'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;
      await repo.restoreFromBackup(data);
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Data berhasil dipulihkan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal memulihkan data: $e')));
      }
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _resetAllData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Semua Data?'),
        content: const Text(
          'Semua booking, pelanggan, dan pengeluaran akan dihapus permanen. Pengaturan GOR, tarif, dan daftar lapangan tetap dipertahankan.\n\nPastikan Anda sudah mencadangkan data jika diperlukan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Reset Data'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(appDatabaseProvider).clearAllBusinessData();
    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Semua data booking, pelanggan, dan kas berhasil direset.',
          ),
        ),
      );
    }
  }

  Future<void> _chatCustomer(Customer customer) async {
    final ok = await WhatsAppHelper.openDirectChat(
      customer.phone,
      name: customer.name,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak dapat membuka WhatsApp di perangkat ini.'),
        ),
      );
    }
  }

  Future<void> _openManageCourts() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ManageCourtsSheet(),
    );
  }

  Future<void> _editOperatingHours(
    ({int openHour, int closeHour}) current,
  ) async {
    final updated = await showDialog<({int openHour, int closeHour})>(
      context: context,
      builder: (_) => _OperatingHoursDialog(
        initialOpenHour: current.openHour,
        initialCloseHour: current.closeHour,
      ),
    );
    if (updated == null) return;

    await ref
        .read(operatingHoursProvider.notifier)
        .updateHours(openHour: updated.openHour, closeHour: updated.closeHour);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Jam operasional diperbarui: ${AppDateFormatter.formatHour(updated.openHour)} – ${AppDateFormatter.formatHour(updated.closeHour)}.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(allCustomersProvider);
    final rateAsync = ref.watch(defaultHourlyRateProvider);
    final hallProfileAsync = ref.watch(hallProfileProvider);
    final courtsAsync = ref.watch(courtsProvider);
    final hoursAsync = ref.watch(operatingHoursProvider);

    String courtsSubtitle = 'Memuat...';
    if (courtsAsync.hasValue) {
      final courts = courtsAsync.value!;
      final activeCount = courts.where((c) => c.isActive).length;
      final inactiveCount = courts.length - activeCount;
      courtsSubtitle = inactiveCount > 0
          ? '$activeCount lapangan aktif · $inactiveCount nonaktif'
          : '$activeCount lapangan aktif';
    }

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          children: [
            Text('Pelanggan & Pengaturan', style: AppTypography.headingScreen),
            const SizedBox(height: 14),
            BentoCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: _openCustomerDirectory,
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Direktori Pelanggan',
                                        style: AppTypography.headingCard,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primarySoft,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: AppColors.primaryActiveBorder,
                                        ),
                                      ),
                                      child: Text(
                                        '${customersAsync.value?.length ?? 0}',
                                        style: AppTypography.labelBadge
                                            .copyWith(
                                              color: AppColors.primary,
                                              fontFeatures:
                                                  AppTypography.tabularFeatures,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          TextButton.icon(
                            onPressed: () => showCustomerFormSheet(context),
                            icon: const Icon(
                              Icons.person_add_alt_1_rounded,
                              size: 18,
                            ),
                            label: const Text('Tambah'),
                          ),
                        ],
                      ),
                    ),
                    customersAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      error: (err, _) => Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Text('Gagal memuat pelanggan: $err'),
                      ),
                      data: (customers) {
                        if (customers.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                            child: Center(
                              child: Text(
                                'Belum ada pelanggan tersimpan.\nPelanggan otomatis tercatat saat membuat booking atau ketuk "+ Tambah".',
                                style: AppTypography.bodySecondary,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          );
                        }

                        final recent = List<Customer>.from(customers)
                          ..sort((a, b) {
                            final cmp = b.updatedAt.compareTo(a.updatedAt);
                            if (cmp != 0) return cmp;
                            return (b.id ?? 0).compareTo(a.id ?? 0);
                          });
                        final preview = recent.take(3).toList();

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (
                              var index = 0;
                              index < preview.length;
                              index++
                            ) ...[
                              const Divider(
                                height: 1,
                                thickness: 1,
                                color: Color(0xFFF1F5F9),
                              ),
                              Builder(
                                builder: (context) {
                                  final c = preview[index];
                                  return InkWell(
                                    onTap: () => showCustomerFormSheet(
                                      context,
                                      existing: c,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 19,
                                            backgroundColor:
                                                AppColors.primarySoft,
                                            child: Text(
                                              c.name.isNotEmpty
                                                  ? c.name[0].toUpperCase()
                                                  : '?',
                                              style: AppTypography.bodyDefault
                                                  .copyWith(
                                                    color: AppColors.primary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  c.name,
                                                  style:
                                                      AppTypography.headingCard,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${PhoneFormatter.formatDisplay(c.phone)} • ${c.bookingCount} booking',
                                                  style: AppTypography
                                                      .bodyCaption
                                                      .copyWith(
                                                        fontFeatures:
                                                            AppTypography
                                                                .tabularFeatures,
                                                      ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          IconButton(
                                            onPressed: () => _chatCustomer(c),
                                            tooltip: 'Chat WhatsApp',
                                            style: IconButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.primarySoft,
                                              foregroundColor:
                                                  AppColors.primary,
                                              minimumSize: const Size(44, 44),
                                              side: const BorderSide(
                                                color: AppColors
                                                    .primaryActiveBorder,
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.chat_bubble_outline_rounded,
                                              size: 19,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: Color(0xFFF1F5F9),
                            ),
                            InkWell(
                              onTap: _openCustomerDirectory,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Lihat Semua Pelanggan →',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.bodyDefault
                                            .copyWith(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text('Pengaturan GOR', style: AppTypography.headingCard),
            ),
            BentoCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SettingsGroupRow(
                      icon: Icons.storefront_outlined,
                      title: 'Profil GOR & Nota',
                      subtitle: hallProfileAsync.hasValue
                          ? hallProfileAsync.value!.hallName
                          : 'Memuat...',
                      extraSubtitle: hallProfileAsync.hasValue
                          ? (hallProfileAsync.value!.paymentInfo.isNotEmpty
                                ? hallProfileAsync.value!.paymentInfo
                                : 'Tambah info rekening untuk nota belum lunas')
                          : null,
                      onTap: hallProfileAsync.hasValue
                          ? () => _editHallProfile(hallProfileAsync.value!)
                          : null,
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFF1F5F9),
                    ),
                    _SettingsGroupRow(
                      icon: Icons.sell_outlined,
                      title: 'Tarif Sewa Default',
                      subtitle: rateAsync.hasValue
                          ? '${CurrencyFormatter.format(rateAsync.value!)} / jam'
                          : 'Memuat...',
                      tabularSubtitle: true,
                      onTap: rateAsync.hasValue
                          ? () => _editDefaultRate(rateAsync.value!)
                          : null,
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFF1F5F9),
                    ),
                    _SettingsGroupRow(
                      icon: Icons.sports_tennis_rounded,
                      title: 'Kelola Lapangan',
                      subtitle: courtsSubtitle,
                      trailingIcon: Icons.chevron_right_rounded,
                      trailingSize: 22,
                      onTap: _openManageCourts,
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFF1F5F9),
                    ),
                    _SettingsGroupRow(
                      icon: Icons.schedule_rounded,
                      title: 'Jam Operasional',
                      subtitle: hoursAsync.hasValue
                          ? '${AppDateFormatter.formatHour(hoursAsync.value!.openHour)} – ${AppDateFormatter.formatHour(hoursAsync.value!.closeHour)}'
                          : 'Memuat...',
                      tabularSubtitle: true,
                      onTap: hoursAsync.hasValue
                          ? () => _editOperatingHours(hoursAsync.value!)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cadangkan & Pulihkan Data',
                    style: AppTypography.headingCard,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Simpan salinan jadwal, pelanggan, dan kas ke file .JSON offline agar data GOR tetap aman.',
                    style: AppTypography.bodyCaption,
                  ),
                  const SizedBox(height: 14),
                  PrimaryPillButton(
                    label: 'Cadangkan Data (.JSON)',
                    icon: Icons.download_rounded,
                    isLoading: _isBackingUp,
                    onPressed: _isSharing ? null : _exportBackup,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryPillButton(
                          label: _isSharing ? 'Menyiapkan...' : 'Bagikan',
                          icon: Icons.share_rounded,
                          onPressed: (_isBackingUp || _isSharing)
                              ? null
                              : _shareBackup,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SecondaryPillButton(
                          label: _isRestoring ? 'Memulihkan...' : 'Pulihkan',
                          icon: Icons.upload_file_rounded,
                          onPressed: _isRestoring ? null : _restoreBackup,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: TextButton.icon(
                      onPressed: _resetAllData,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      label: const Text('Reset Semua Data'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _HallProfileSheet extends StatefulWidget {
  const _HallProfileSheet({
    required this.initialHallName,
    required this.initialPaymentInfo,
  });

  final String initialHallName;
  final String initialPaymentInfo;

  @override
  State<_HallProfileSheet> createState() => _HallProfileSheetState();
}

class _HallProfileSheetState extends State<_HallProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _hallNameController;
  late final TextEditingController _paymentInfoController;

  @override
  void initState() {
    super.initState();
    _hallNameController = TextEditingController(text: widget.initialHallName);
    _paymentInfoController = TextEditingController(
      text: widget.initialPaymentInfo,
    );
  }

  @override
  void dispose() {
    _hallNameController.dispose();
    _paymentInfoController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop((
      hallName: _hallNameController.text.trim(),
      paymentInfo: _paymentInfoController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.borderDashed,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Profil GOR & Nota',
                          style: AppTypography.headingScreen,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Tutup',
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _hallNameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama GOR *',
                      hintText: 'GOR Badminton Shuttlo',
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? 'Nama GOR wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _paymentInfoController,
                    maxLines: 3,
                    minLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Info Transfer / Rekening (Opsional)',
                      hintText: 'Contoh: BCA 1234567890 a.n. Admin GOR',
                      helperText: 'Tampil di nota WhatsApp jika status DP atau Belum Bayar.',
                    ),
                  ),
                  const SizedBox(height: 18),
                  PrimaryPillButton(
                    label: 'Simpan Profil',
                    icon: Icons.check_rounded,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ManageCourtsSheet extends ConsumerStatefulWidget {
  const _ManageCourtsSheet();

  @override
  ConsumerState<_ManageCourtsSheet> createState() => _ManageCourtsSheetState();
}

class _ManageCourtsSheetState extends ConsumerState<_ManageCourtsSheet> {
  String? _errorMessage;

  String _suggestNextCourtName(List<Court> courts) {
    var maxNum = courts.length;
    for (final c in courts) {
      final match = RegExp(r'(\d+)\s*$').firstMatch(c.name.trim());
      if (match != null) {
        final parsed = int.tryParse(match.group(1)!) ?? 0;
        if (parsed > maxNum) maxNum = parsed;
      }
    }
    return 'Lapangan ${maxNum + 1}';
  }

  Future<void> _openCourtForm({
    required List<Court> existingCourts,
    required int defaultRate,
    Court? existing,
  }) async {
    setState(() => _errorMessage = null);

    final result = await showDialog<({String name, int? hourlyRate})>(
      context: context,
      builder: (ctx) => _CourtFormDialog(
        initialName: existing?.name ?? _suggestNextCourtName(existingCourts),
        initialHourlyRate: existing?.hourlyRate,
        defaultRate: defaultRate,
        isEditing: existing != null,
      ),
    );

    if (result == null) return;
    final db = ref.read(appDatabaseProvider);
    if (existing == null) {
      await db.addCourt(name: result.name, hourlyRate: result.hourlyRate);
    } else {
      await db.updateCourt(
        id: existing.id,
        name: result.name,
        hourlyRate: result.hourlyRate,
      );
    }
    ref.read(dataVersionProvider.notifier).bump();
  }

  Future<void> _deleteCourt(Court court, int activeCount) async {
    if (court.isActive && activeCount <= 1) {
      setState(() => _errorMessage = 'Minimal harus ada 1 lapangan aktif.');
      return;
    }
    setState(() => _errorMessage = null);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Lapangan?'),
        content: Text(
          'Hapus "${court.name}" secara permanen? Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(appDatabaseProvider).deleteCourt(court.id);
      ref.read(dataVersionProvider.notifier).bump();
    } on StateError catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    }
  }

  Future<void> _toggleCourtActive(
    Court court,
    bool nextActive,
    int activeCount,
  ) async {
    if (!nextActive && court.isActive && activeCount <= 1) {
      setState(() => _errorMessage = 'Minimal harus ada 1 lapangan aktif.');
      return;
    }
    setState(() => _errorMessage = null);

    try {
      await ref
          .read(appDatabaseProvider)
          .setCourtActive(id: court.id, isActive: nextActive);
      ref.read(dataVersionProvider.notifier).bump();
    } on StateError catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courtsAsync = ref.watch(courtsProvider);
    final countsAsync = ref.watch(courtBookingCountsProvider);
    final defaultRateAsync = ref.watch(defaultHourlyRateProvider);

    final courts = courtsAsync.value ?? const <Court>[];
    final bookingCounts = countsAsync.value ?? const <int, int>{};
    final defaultRate = defaultRateAsync.value ?? 80000;
    final activeCount = courts.where((c) => c.isActive).length;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.borderDashed,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Kelola Lapangan',
                          style: AppTypography.headingScreen,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Tutup',
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.dangerSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.dangerBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.danger,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: AppTypography.bodyCaption.copyWith(
                                color: AppColors.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Flexible(
                    child: courtsAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      error: (err, _) => Text('Gagal memuat lapangan: $err'),
                      data: (_) => ListView.separated(
                        shrinkWrap: true,
                        itemCount: courts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final court = courts[index];
                          final bookingCount = bookingCounts[court.id] ?? 0;
                          final hasBookings = bookingCount > 0;
                          final rateText = court.hourlyRate != null
                              ? '${CurrencyFormatter.format(court.hourlyRate!)} / jam (Khusus)'
                              : '${CurrencyFormatter.format(defaultRate)} / jam (Default)';

                          return BentoCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              court.name,
                                              style: AppTypography.headingCard
                                                  .copyWith(
                                                    color: court.isActive
                                                        ? AppColors.textPrimary
                                                        : AppColors.textMuted,
                                                  ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: court.isActive
                                                  ? AppColors.lunasBg
                                                  : AppColors.slotEmpty,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: court.isActive
                                                  ? null
                                                  : Border.all(
                                                      color: AppColors
                                                          .borderSubtle,
                                                    ),
                                            ),
                                            child: Text(
                                              court.isActive
                                                  ? 'Aktif'
                                                  : 'Nonaktif',
                                              style: AppTypography.labelBadge
                                                  .copyWith(
                                                    color: court.isActive
                                                        ? AppColors.lunasText
                                                        : AppColors.textMuted,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        rateText,
                                        style: AppTypography.bodyCaption
                                            .copyWith(
                                              fontFeatures:
                                                  AppTypography.tabularFeatures,
                                            ),
                                      ),
                                      if (hasBookings) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          '$bookingCount riwayat booking · Nonaktifkan jika tidak dipakai',
                                          style: AppTypography.labelBadge
                                              .copyWith(
                                                color: AppColors.textMuted,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  onPressed: () => _openCourtForm(
                                    existingCourts: courts,
                                    defaultRate: defaultRate,
                                    existing: court,
                                  ),
                                  tooltip: 'Ubah ${court.name}',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                if (hasBookings)
                                  Switch(
                                    value: court.isActive,
                                    activeThumbColor: AppColors.primary,
                                    onChanged: (val) => _toggleCourtActive(
                                      court,
                                      val,
                                      activeCount,
                                    ),
                                  )
                                else
                                  IconButton(
                                    onPressed: () =>
                                        _deleteCourt(court, activeCount),
                                    tooltip: 'Hapus ${court.name}',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: AppColors.danger,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  PrimaryPillButton(
                    label: 'Tambah Lapangan',
                    icon: Icons.add_rounded,
                    onPressed: () => _openCourtForm(
                      existingCourts: courts,
                      defaultRate: defaultRate,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OperatingHoursDialog extends StatefulWidget {
  const _OperatingHoursDialog({
    required this.initialOpenHour,
    required this.initialCloseHour,
  });

  final int initialOpenHour;
  final int initialCloseHour;

  @override
  State<_OperatingHoursDialog> createState() => _OperatingHoursDialogState();
}

class _OperatingHoursDialogState extends State<_OperatingHoursDialog> {
  late int _openHour;
  late int _closeHour;

  @override
  void initState() {
    super.initState();
    _openHour = widget.initialOpenHour;
    _closeHour = widget.initialCloseHour;
  }

  bool get _isValid => _closeHour > _openHour;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Jam Operasional'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<int>(
            initialValue: _openHour,
            decoration: const InputDecoration(labelText: 'Jam Buka'),
            items: List.generate(24, (h) {
              return DropdownMenuItem(
                value: h,
                child: Text(
                  AppDateFormatter.formatHour(h),
                  style: AppTypography.bodyDefault.copyWith(
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              );
            }),
            onChanged: (val) {
              if (val != null) setState(() => _openHour = val);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _closeHour,
            decoration: const InputDecoration(labelText: 'Jam Tutup'),
            items: List.generate(24, (idx) {
              final h = idx + 1;
              return DropdownMenuItem(
                value: h,
                child: Text(
                  AppDateFormatter.formatHour(h),
                  style: AppTypography.bodyDefault.copyWith(
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
              );
            }),
            onChanged: (val) {
              if (val != null) setState(() => _closeHour = val);
            },
          ),
          if (!_isValid) ...[
            const SizedBox(height: 10),
            Text(
              'Jam tutup harus lebih besar dari jam buka.',
              style: AppTypography.bodyCaption.copyWith(
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _isValid
              ? () =>
                    Navigator.of(context)
                        .pop((openHour: _openHour, closeHour: _closeHour))
              : null,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _CourtFormDialog extends StatefulWidget {
  const _CourtFormDialog({
    required this.initialName,
    required this.initialHourlyRate,
    required this.defaultRate,
    required this.isEditing,
  });

  final String initialName;
  final int? initialHourlyRate;
  final int defaultRate;
  final bool isEditing;

  @override
  State<_CourtFormDialog> createState() => _CourtFormDialogState();
}

class _CourtFormDialogState extends State<_CourtFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _rateController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _rateController = TextEditingController(
      text: widget.initialHourlyRate?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isEditing ? 'Ubah Lapangan' : 'Tambah Lapangan'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nama Lapangan *',
                hintText: 'Contoh: Lapangan 3',
              ),
              validator: (val) => (val == null || val.trim().isEmpty)
                  ? 'Nama lapangan wajib diisi'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _rateController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Tarif Khusus / Jam (Opsional)',
                hintText:
                    'Default: ${CurrencyFormatter.format(widget.defaultRate)}',
                helperText: 'Kosongkan untuk pakai tarif default.',
                helperMaxLines: 2,
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) return null;
                if (CurrencyFormatter.parseDigits(val) <= 0) {
                  return 'Tarif harus > 0';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final rawRate = _rateController.text.trim();
            final parsedRate = rawRate.isEmpty
                ? null
                : CurrencyFormatter.parseDigits(rawRate);
            Navigator.of(
              context,
            ).pop((name: _nameController.text.trim(), hourlyRate: parsedRate));
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _SettingsGroupRow extends StatelessWidget {
  const _SettingsGroupRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.extraSubtitle,
    this.trailingIcon = Icons.edit_outlined,
    this.trailingSize = 20,
    this.tabularSubtitle = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? extraSubtitle;
  final IconData trailingIcon;
  final double trailingSize;
  final bool tabularSubtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.headingCard),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: tabularSubtitle
                          ? AppTypography.bodySecondary.copyWith(
                              fontFeatures: AppTypography.tabularFeatures,
                            )
                          : AppTypography.bodySecondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (extraSubtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        extraSubtitle!,
                        style: AppTypography.bodyCaption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                trailingIcon,
                color: AppColors.textMuted,
                size: trailingSize,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefaultRateDialog extends StatefulWidget {
  const _DefaultRateDialog({required this.initialRate});

  final int initialRate;

  @override
  State<_DefaultRateDialog> createState() => _DefaultRateDialogState();
}

class _DefaultRateDialogState extends State<_DefaultRateDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialRate.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tarif Default Lapangan'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Tarif per Jam (Rp)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            final rate = CurrencyFormatter.parseDigits(_controller.text);
            if (rate > 0) Navigator.of(context).pop(rate);
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
