import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/customer.dart';
import 'database_provider.dart';

class CustomerSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
}

final customerSearchProvider = NotifierProvider<CustomerSearchNotifier, String>(
  CustomerSearchNotifier.new,
);

final allCustomersProvider = FutureProvider<List<Customer>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(customerRepositoryProvider).getCustomers();
});

final customersProvider = FutureProvider<List<Customer>>((ref) async {
  ref.watch(dataVersionProvider);
  final query = ref.watch(customerSearchProvider);
  return ref.watch(customerRepositoryProvider).getCustomers(query: query);
});
