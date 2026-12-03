import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/phone_formatter.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../core/widgets/bento_card.dart';
import '../../data/models/customer.dart';
import '../../providers/customer_provider.dart';
import '../../providers/database_provider.dart';
import 'widgets/customer_form_sheet.dart';

class CustomerDirectoryScreen extends ConsumerStatefulWidget {
  const CustomerDirectoryScreen({super.key});

  @override
  ConsumerState<CustomerDirectoryScreen> createState() =>
      _CustomerDirectoryScreenState();
}

class _CustomerDirectoryScreenState
    extends ConsumerState<CustomerDirectoryScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(customerSearchProvider.notifier).setQuery('');
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  Future<void> _deleteCustomer(Customer customer) async {
    if (customer.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pelanggan?'),
        content: Text(
          'Hapus "${customer.name}" dari direktori pelanggan?\n\nRiwayat booking sebelumnya tetap tersimpan.',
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

    await ref.read(customerRepositoryProvider).deleteCustomer(customer.id!);
    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pelanggan "${customer.name}" dihapus.')),
      );
    }
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(customerSearchProvider.notifier).setQuery('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customersProvider);
    final query = ref.watch(customerSearchProvider).trim();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 4,
        title: Text(
          'Direktori Pelanggan',
          style: AppTypography.headingScreen,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: () => showCustomerFormSheet(context),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Tambah'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.card,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                ref.read(customerSearchProvider.notifier).setQuery(val);
                setState(() {});
              },
              decoration: InputDecoration(
                hintText: 'Cari nama atau nomor WhatsApp...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Hapus pencarian',
                        onPressed: _clearSearch,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                    : null,
              ),
            ),
          ),
          const Divider(
            height: 1,
            thickness: 1,
            color: AppColors.borderSubtle,
          ),
          Expanded(
            child: customersAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Gagal memuat pelanggan: $err'),
                ),
              ),
              data: (customers) {
                if (customers.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.people_outline_rounded,
                              color: AppColors.primary,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            query.isNotEmpty
                                ? 'Pelanggan tidak ditemukan untuk "$query".'
                                : 'Belum ada pelanggan tersimpan.\nPelanggan tercatat otomatis saat membuat booking atau ketuk "+ Tambah".',
                            style: AppTypography.bodySecondary,
                            textAlign: TextAlign.center,
                          ),
                          if (query.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: _clearSearch,
                              child: const Text('Reset Pencarian'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    MediaQuery.viewPaddingOf(context).bottom + 24,
                  ),
                  itemCount: customers.length,
                  itemBuilder: (context, index) {
                    final customer = customers[index];
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: index < customers.length - 1 ? 10 : 0,
                      ),
                      child: BentoCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        onTap: () => showCustomerFormSheet(
                          context,
                          existing: customer,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: AppColors.primarySoft,
                              child: Text(
                                customer.name.isNotEmpty
                                    ? customer.name[0].toUpperCase()
                                    : '?',
                                style: AppTypography.bodyDefault.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    customer.name,
                                    style: AppTypography.headingCard,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${PhoneFormatter.formatDisplay(customer.phone)} • ${customer.bookingCount} booking',
                                    style: AppTypography.bodyCaption.copyWith(
                                      fontFeatures:
                                          AppTypography.tabularFeatures,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (customer.notes != null &&
                                      customer.notes!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      customer.notes!,
                                      style: AppTypography.bodyCaption.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              onPressed: () => _chatCustomer(customer),
                              tooltip: 'Chat WhatsApp',
                              style: IconButton.styleFrom(
                                backgroundColor: AppColors.primarySoft,
                                foregroundColor: AppColors.primary,
                                minimumSize: const Size(44, 44),
                                side: const BorderSide(
                                  color: AppColors.primaryActiveBorder,
                                ),
                              ),
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 19,
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Opsi ${customer.name}',
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                size: 20,
                                color: AppColors.textMuted,
                              ),
                              onSelected: (value) {
                                if (value == 'edit') {
                                  showCustomerFormSheet(
                                    context,
                                    existing: customer,
                                  );
                                } else if (value == 'delete') {
                                  _deleteCustomer(customer);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Row(
                                    children: [
                                      Icon(Icons.edit_outlined, size: 18),
                                      SizedBox(width: 8),
                                      Text('Ubah'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: AppColors.danger,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Hapus',
                                        style:
                                            TextStyle(color: AppColors.danger),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
