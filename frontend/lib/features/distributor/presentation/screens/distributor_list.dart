import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/design_system.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../../orders/presentation/screens/orders_page.dart';
import '../../../shop/presentation/screens/product_list.dart';

class DistributorList extends StatefulWidget {
  const DistributorList({super.key});

  @override
  State<DistributorList> createState() => _DistributorListState();
}

class _DistributorListState extends State<DistributorList> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _distributors = [];

  @override
  void initState() {
    super.initState();
    _fetchDistributors();
  }

  Future<void> _fetchDistributors() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final apiClient = context.read<ApiClient>();
      final res = await apiClient.get('/distributors/public/all');
      if (res is List) {
        if (!mounted) return;
        setState(() {
          _distributors = res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _isLoading = false;
        });
        return;
      }
      throw Exception('Unexpected response format');
    } catch (e) {
      debugPrint('[DistributorList] Error fetching distributors: $e');
      if (mounted) {
        setState(() {
          _error = 'Could not load stock partners. Pull down to retry.';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          "Stock Partners",
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: false,
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const OrdersPage()),
            ),
            icon: const Icon(Icons.receipt_long_rounded, size: 18, color: AppColors.primary),
            label: const Text(
              "My Orders",
              style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _fetchDistributors,
              child: _error != null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.error, fontSize: 15),
                            ),
                          ),
                        ),
                      ],
                    )
                  : _distributors.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            "No stock partners available in your area yet.",
                            style: TextStyle(color: AppColors.textMuted, fontSize: 15),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      itemCount: _distributors.length,
                      itemBuilder: (context, index) {
                        final d = _distributors[index];
                        final colors = [
                          AppColors.primary,
                          AppColors.secondary,
                          AppColors.freshGreen,
                          AppColors.skyBlue,
                        ];
                        final color = colors[index % colors.length];

                        return _buildDistributorCard(context, d, color);
                      },
                    ),
            ),
    );
  }

  Widget _buildDistributorCard(
    BuildContext context,
    Map<String, dynamic> item,
    Color color,
  ) {
    final id = (item['id'] ?? item['_id'] ?? '').toString();
    final name = item['name']?.toString() ?? 'Distributor Agency';
    final category = item['category']?.toString() ?? 'Wholesale Goods';
    final ratingNum = (item['rating'] as num?)?.toDouble() ?? 0.0;
    final ratingLabel = ratingNum > 0 ? "${ratingNum.toStringAsFixed(1)} Rating" : "New Partner";
    final productCount = (item['productCount'] as num?)?.toInt() ?? 0;
    final phone = item['phone']?.toString() ?? '';
    final address = item['address']?.toString() ?? '';
    final status = (item['status']?.toString() ?? 'open').toLowerCase();
    final isOpen = status == 'open';
    final statusLabel = status == 'open'
        ? 'OPEN'
        : status == 'updating'
            ? 'UPDATING'
            : status == 'paused'
                ? 'PAUSED'
                : 'CLOSED';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.soft,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isOpen ? Colors.green.withOpacity(0.12) : Colors.orange.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                color: isOpen ? Colors.green.shade800 : Colors.orange.shade800,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Text(
                              category,
                              style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                          if (address.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                address,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const Divider(height: 1),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildSmallInfo(
                            Icons.inventory_2_outlined,
                            productCount > 0 ? "$productCount Products Available" : (phone.isNotEmpty ? phone : "Catalog Pending"),
                          ),
                          _buildSmallInfo(Icons.star_rounded, ratingLabel),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: id.isEmpty
                              ? null
                              : () {
                                  final userId = context.read<AuthController>().currentUser?.id ?? '';
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ProductList(
                                        shopName: name,
                                        shopId: id,
                                        customerId: userId,
                                      ),
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: const Text("View Wholesale Catalog"),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmallInfo(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
