import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/phone_formatter.dart';
import '../../../core/widgets/primary_pill_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/booking.dart';
import '../../../data/models/court.dart';
import '../../../data/models/customer.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../providers/customer_provider.dart';
import '../../../providers/database_provider.dart';

Future<Booking?> showBookingFormSheet(
  BuildContext context, {
  Booking? existingBooking,
  DateTime? initialDate,
  int? initialCourtId,
  int? initialStartHour,
}) {
  return showModalBottomSheet<Booking>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BookingFormSheet(
      existingBooking: existingBooking,
      initialDate: initialDate,
      initialCourtId: initialCourtId,
      initialStartHour: initialStartHour,
    ),
  );
}

class BookingFormSheet extends ConsumerStatefulWidget {
  const BookingFormSheet({
    super.key,
    this.existingBooking,
    this.initialDate,
    this.initialCourtId,
    this.initialStartHour,
  });

  final Booking? existingBooking;
  final DateTime? initialDate;
  final int? initialCourtId;
  final int? initialStartHour;

  @override
  ConsumerState<BookingFormSheet> createState() => _BookingFormSheetState();
}

class _BookingFormSheetState extends ConsumerState<BookingFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _rateController;
  late final TextEditingController _dpController;
  late final TextEditingController _notesController;

  late DateTime _date;
  late int _courtId;
  late int _startHour;
  late int _duration;
  int _hourlyRate = AppDatabase.defaultHourlyRate;
  int _dpAmount = 0;

  bool _isSaving = false;
  String? _conflictMessage;
  bool _rateInitialized = false;
  bool _courtInitialized = false;
  bool _hoursInitialized = false;

  bool get _isEditing => widget.existingBooking != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingBooking;
    if (existing != null) {
      _nameController = TextEditingController(text: existing.customerName);
      _phoneController = TextEditingController(
        text: PhoneFormatter.formatDisplay(existing.customerPhone)
            .replaceAll('-', ''),
      );
      _hourlyRate = existing.hourlyRate;
      _dpAmount = existing.dpAmount;
      _rateInitialized = true;
      _courtInitialized = true;
      _hoursInitialized = true;
      _date = AppDateFormatter.parseDateKey(existing.date);
      _courtId = existing.courtId;
      _startHour = existing.startHour;
      _duration = existing.duration;
      _notesController = TextEditingController(text: existing.notes ?? '');
    } else {
      _nameController = TextEditingController();
      _phoneController = TextEditingController();
      _notesController = TextEditingController();
      final now = DateTime.now();
      _date = widget.initialDate ?? DateTime(now.year, now.month, now.day);
      _courtId = widget.initialCourtId ?? 1;
      _startHour = widget.initialStartHour ?? 18;
      _duration = 2;
    }

    _rateController = TextEditingController(text: _hourlyRate.toString());
    _dpController = TextEditingController(text: _dpAmount.toString());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkConflict();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _rateController.dispose();
    _dpController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  ({int openHour, int closeHour}) get _currentHours =>
      ref.read(operatingHoursProvider).value ??
      (
        openHour: AppDatabase.defaultOpenHour,
        closeHour: AppDatabase.defaultCloseHour,
      );

  int _maxDurationForStart(int startHour, int closeHour) =>
      (closeHour - startHour).clamp(1, 5);

  int get _totalAmount =>
      Booking.calculateTotal(duration: _duration, hourlyRate: _hourlyRate);

  int get _remainingAmount => Booking.calculateRemaining(
    totalAmount: _totalAmount,
    dpAmount: _dpAmount,
  );

  PaymentStatus get _derivedStatus => Booking.derivePaymentStatus(
    totalAmount: _totalAmount,
    dpAmount: _dpAmount,
  );

  Future<void> _checkConflict() async {
    final repo = ref.read(bookingRepositoryProvider);
    final conflict = await repo.checkConflict(
      date: AppDateFormatter.toDateKey(_date),
      courtId: _courtId,
      startHour: _startHour,
      duration: _duration,
      excludeBookingId: widget.existingBooking?.id,
    );
    if (!mounted) return;
    final courts = ref.read(courtsProvider).value ?? const <Court>[];
    String courtName = 'Lapangan $_courtId';
    for (final c in courts) {
      if (c.id == _courtId) {
        courtName = c.name;
        break;
      }
    }
    setState(() {
      if (conflict != null) {
        final range = AppDateFormatter.formatHourRange(
          conflict.startHour,
          conflict.endHour,
        );
        _conflictMessage =
            'Jadwal bentrok dengan ${conflict.customerName} ($range) di $courtName.';
      } else {
        _conflictMessage = null;
      }
    });
  }

  void _applyQuickPayment(String mode) {
    final total = _totalAmount;
    final nextDp = switch (mode) {
      'lunas' => total,
      'dp50' => (total / 2).round(),
      _ => 0,
    };
    setState(() {
      _dpAmount = nextDp;
      _dpController.text = nextDp.toString();
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() => _date = picked);
      await _checkConflict();
    }
  }

  void _selectCustomer(Customer customer) {
    setState(() {
      _nameController.text = customer.name;
      _phoneController.text = PhoneFormatter.formatDisplay(customer.phone)
          .replaceAll('-', '');
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final hours = _currentHours;
    final clampedStart = _startHour.clamp(hours.openHour, hours.closeHour - 1);
    final clampedDuration = _duration.clamp(
      1,
      _maxDurationForStart(clampedStart, hours.closeHour),
    );
    if (clampedStart < hours.openHour ||
        clampedStart + clampedDuration > hours.closeHour) {
      setState(() {
        _conflictMessage =
            'Jam booking harus dalam jam operasional (${AppDateFormatter.formatHour(hours.openHour)} – ${AppDateFormatter.formatHour(hours.closeHour)}).';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _conflictMessage = null;
    });

    try {
      final repo = ref.read(bookingRepositoryProvider);
      final dateKey = AppDateFormatter.toDateKey(_date);
      final Booking saved;
      if (_isEditing) {
        saved = await repo.updateBooking(
          existing: widget.existingBooking!,
          customerName: _nameController.text,
          customerPhone: _phoneController.text,
          date: dateKey,
          courtId: _courtId,
          startHour: clampedStart,
          duration: clampedDuration,
          hourlyRate: _hourlyRate,
          dpAmount: _dpAmount,
          notes: _notesController.text,
        );
      } else {
        saved = await repo.createBooking(
          customerName: _nameController.text,
          customerPhone: _phoneController.text,
          date: dateKey,
          courtId: _courtId,
          startHour: clampedStart,
          duration: clampedDuration,
          hourlyRate: _hourlyRate,
          dpAmount: _dpAmount,
          notes: _notesController.text,
        );
      }
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) Navigator.of(context).pop(saved);
    } on BookingConflictException catch (e) {
      if (mounted) {
        setState(() => _conflictMessage = e.message);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultRateAsync = ref.watch(defaultHourlyRateProvider);
    final activeCourtsAsync = ref.watch(activeCourtsProvider);
    final hoursAsync = ref.watch(operatingHoursProvider);

    final activeCourts = activeCourtsAsync.value ?? const <Court>[];
    final defaultRate = defaultRateAsync.value ?? AppDatabase.defaultHourlyRate;
    final hours =
        hoursAsync.value ??
        (
          openHour: AppDatabase.defaultOpenHour,
          closeHour: AppDatabase.defaultCloseHour,
        );

    if (!_hoursInitialized && hoursAsync.hasValue) {
      _startHour = (widget.initialStartHour ?? 18).clamp(
        hours.openHour,
        hours.closeHour - 1,
      );
      _duration = (_startHour + 2 <= hours.closeHour) ? 2 : 1;
      _hoursInitialized = true;
    }

    if (!_courtInitialized && activeCourts.isNotEmpty) {
      final preferredId = widget.initialCourtId ?? _courtId;
      final matched = activeCourts.firstWhere(
        (c) => c.id == preferredId,
        orElse: () => activeCourts.first,
      );
      _courtId = matched.id;
      _courtInitialized = true;
    }

    if (!_rateInitialized &&
        defaultRateAsync.hasValue &&
        activeCourtsAsync.hasValue) {
      Court? selectedCourt;
      for (final c in activeCourts) {
        if (c.id == _courtId) {
          selectedCourt = c;
          break;
        }
      }
      _hourlyRate = selectedCourt?.effectiveRate(defaultRate) ?? defaultRate;
      _rateController.text = _hourlyRate.toString();
      _rateInitialized = true;
    }

    final effectiveStartHour = _startHour.clamp(
      hours.openHour,
      hours.closeHour - 1,
    );
    final maxDuration = _maxDurationForStart(
      effectiveStartHour,
      hours.closeHour,
    );
    final effectiveDuration = _duration.clamp(1, maxDuration);
    if (effectiveStartHour != _startHour) _startHour = effectiveStartHour;
    if (effectiveDuration != _duration) _duration = effectiveDuration;

    final customersAsync = ref.watch(customersProvider);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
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
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _isEditing ? 'Ubah Booking' : 'Booking Baru',
                          style: AppTypography.headingScreen,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Tutup',
                      ),
                    ],
                  ),
                  if (_conflictMessage != null) ...[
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.danger,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _conflictMessage!,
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
                  const SizedBox(height: 12),
                  if (!_isEditing &&
                      customersAsync.hasValue &&
                      customersAsync.value!.isNotEmpty) ...[
                    Text(
                      'Pelanggan Tersimpan',
                      style: AppTypography.bodyCaption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: customersAsync.value!.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final c = customersAsync.value![index];
                          return ActionChip(
                            avatar: const Icon(
                              Icons.person_outline_rounded,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            label: Text(c.name),
                            backgroundColor: AppColors.primarySoft,
                            side: const BorderSide(
                              color: AppColors.primaryActiveBorder,
                            ),
                            shape: const StadiumBorder(),
                            onPressed: () => _selectCustomer(c),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama Pemesan *',
                      hintText: 'Contoh: Andi Pratama',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Nama pemesan wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'No. HP / WhatsApp *',
                      hintText: '081234567890',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (val) {
                      final normalized = PhoneFormatter.normalize(val ?? '');
                      if (normalized.length < 9) {
                        return 'Masukkan nomor WhatsApp yang valid';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Lapangan',
                    style: AppTypography.bodyCaption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (activeCourts.isNotEmpty)
                    _FormCourtSelector(
                      courts: activeCourts,
                      selectedCourtId: _courtId,
                      onSelect: (court) {
                        setState(() {
                          _courtId = court.id;
                          if (!_isEditing) {
                            _hourlyRate = court.effectiveRate(defaultRate);
                            _rateController.text = _hourlyRate.toString();
                          }
                        });
                        _checkConflict();
                      },
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: InkWell(
                          onTap: _pickDate,
                          borderRadius: BorderRadius.circular(14),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal',
                              prefixIcon: Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                              ),
                            ),
                            child: Text(
                              AppDateFormatter.formatShortDate(_date),
                              style: AppTypography.bodyDefault,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 4,
                        child: DropdownButtonFormField<int>(
                          key: ValueKey(
                            'start-${hours.openHour}-${hours.closeHour}-$effectiveStartHour',
                          ),
                          initialValue: effectiveStartHour,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Jam Mulai',
                          ),
                          items: List.generate(
                            hours.closeHour - hours.openHour,
                            (idx) {
                              final h = hours.openHour + idx;
                              return DropdownMenuItem(
                                value: h,
                                child: Text(
                                  AppDateFormatter.formatHour(h),
                                  style: AppTypography.bodyDefault.copyWith(
                                    fontFeatures: AppTypography.tabularFeatures,
                                  ),
                                ),
                              );
                            },
                          ),
                          onChanged: (val) {
                            if (val == null) return;
                            setState(() {
                              _startHour = val;
                              final nextMax = _maxDurationForStart(
                                val,
                                hours.closeHour,
                              );
                              if (_duration > nextMax) {
                                _duration = nextMax;
                              }
                            });
                            _checkConflict();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Durasi (${AppDateFormatter.formatHourRange(_startHour, _startHour + _duration)})',
                              style: AppTypography.bodyCaption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: List.generate(maxDuration, (idx) {
                                final dur = idx + 1;
                                final selected = _duration == dur;
                                return ChoiceChip(
                                  label: Text('$dur Jam'),
                                  selected: selected,
                                  onSelected: (_) {
                                    setState(() => _duration = dur);
                                    _checkConflict();
                                  },
                                  selectedColor: AppColors.primary,
                                  backgroundColor: AppColors.slotEmpty,
                                  labelStyle: AppTypography.bodyCaption
                                      .copyWith(
                                        color: selected
                                            ? Colors.white
                                            : AppColors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                  shape: const StadiumBorder(),
                                  side: BorderSide(
                                    color: selected
                                        ? AppColors.primary
                                        : AppColors.borderSubtle,
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _rateController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Tarif / Jam (Rp)',
                          ),
                          onChanged: (val) {
                            setState(() {
                              _hourlyRate = CurrencyFormatter.parseDigits(val);
                            });
                          },
                          validator: (val) {
                            if (CurrencyFormatter.parseDigits(val ?? '') <= 0) {
                              return 'Tarif harus > 0';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _dpController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Uang Muka / Bayar (Rp)',
                          ),
                          onChanged: (val) {
                            setState(() {
                              _dpAmount = CurrencyFormatter.parseDigits(val);
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _QuickPayChip(
                        label: 'Bayar Lunas',
                        selected: _dpAmount >= _totalAmount && _totalAmount > 0,
                        onTap: () => _applyQuickPayment('lunas'),
                      ),
                      _QuickPayChip(
                        label: 'DP 50%',
                        selected:
                            _totalAmount > 0 &&
                            _dpAmount == (_totalAmount / 2).round(),
                        onTap: () => _applyQuickPayment('dp50'),
                      ),
                      _QuickPayChip(
                        label: 'Belum Bayar',
                        selected: _dpAmount == 0,
                        onTap: () => _applyQuickPayment('belum'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.primaryActiveBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Total Biaya',
                                style: AppTypography.bodySecondary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              CurrencyFormatter.format(_totalAmount),
                              style: AppTypography.tabularNumeric,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Sisa Bayar',
                                style: AppTypography.bodySecondary,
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
                                      CurrencyFormatter.format(
                                        _remainingAmount,
                                      ),
                                      style: AppTypography.tabularNumeric
                                          .copyWith(
                                            color: _remainingAmount > 0
                                                ? AppColors.danger
                                                : AppColors.lunasText,
                                          ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusBadge(status: _derivedStatus),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                      hintText: 'Contoh: Tambah 1 slop kok, bayar transfer',
                    ),
                  ),
                  const SizedBox(height: 16),
                  PrimaryPillButton(
                    label: _isEditing ? 'Simpan Perubahan' : 'Simpan Booking',
                    icon: Icons.check_circle_outline_rounded,
                    isLoading: _isSaving,
                    onPressed: _conflictMessage != null ? null : _submit,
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

class _FormCourtSelector extends StatelessWidget {
  const _FormCourtSelector({
    required this.courts,
    required this.selectedCourtId,
    required this.onSelect,
  });

  final List<Court> courts;
  final int selectedCourtId;
  final ValueChanged<Court> onSelect;

  Widget _buildChip(Court court, {bool expand = true}) {
    final selected = selectedCourtId == court.id;
    return InkWell(
      onTap: () => onSelect(court),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 48,
        constraints: BoxConstraints(minWidth: expand ? 0 : 76),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.slotEmpty,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderSubtle,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            court.shortLabel,
            style: AppTypography.bodyDefault.copyWith(
              color: selected ? Colors.white : AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (courts.length <= 4) {
      return Row(
        children: List.generate(courts.length, (index) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: index < courts.length - 1 ? 8 : 0,
              ),
              child: _buildChip(courts[index], expand: true),
            ),
          );
        }),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(courts.length, (index) {
          return Padding(
            padding: EdgeInsets.only(right: index < courts.length - 1 ? 8 : 0),
            child: _buildChip(courts[index], expand: false),
          );
        }),
      ),
    );
  }
}

class _QuickPayChip extends StatelessWidget {
  const _QuickPayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.slotEmpty,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderSubtle,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.bodyCaption.copyWith(
            color: selected ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
