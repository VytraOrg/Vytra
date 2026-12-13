import 'package:flutter/material.dart';
import '../../../../core/design_system.dart';
import 'distributor_controller.dart';
import 'distributor_models.dart';
import 'distributor_ui.dart';

class DistributorSalesReport extends StatelessWidget {
  const DistributorSalesReport({super.key});

  @override
  Widget build(BuildContext context) {
    final c = DistributorController.instance;

    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final activeOrders =
            c.orders.where((o) => o.status != DeliveryStatus.cancelled).toList();
        final deliveredOrders =
            c.orders.where((o) => o.status == DeliveryStatus.delivered).toList();
        final deliveredValue =
            deliveredOrders.fold<double>(0, (sum, o) => sum + o.grandTotal);

        // 30-day growth calculation
        final now = DateTime.now();
        final thirtyDaysAgo = now.subtract(const Duration(days: 30));
        final sixtyDaysAgo = now.subtract(const Duration(days: 60));

        final current30d = activeOrders
            .where((o) => o.placedAt.isAfter(thirtyDaysAgo))
            .fold<double>(0, (sum, o) => sum + o.grandTotal);
        final prev30d = activeOrders
            .where((o) =>
                o.placedAt.isAfter(sixtyDaysAgo) &&
                o.placedAt.isBefore(thirtyDaysAgo))
            .fold<double>(0, (sum, o) => sum + o.grandTotal);

        final String growthLabel;
        final Color growthColor;
        if (prev30d > 0) {
          final pct = ((current30d - prev30d) / prev30d) * 100;
          final sign = pct >= 0 ? '+' : '';
          growthLabel = '$sign${pct.toStringAsFixed(1)}%';
          growthColor = pct >= 0 ? DColors.green : DColors.red;
        } else if (current30d > 0) {
          growthLabel = formatInr(current30d);
          growthColor = DColors.blue;
        } else {
          growthLabel = '0%';
          growthColor = DColors.grey;
        }

        // Group by Shop Name
        final Map<String, ({double total, int count})> shopMap = {};
        for (final o in activeOrders) {
          final prev = shopMap[o.shopName];
          shopMap[o.shopName] = (
            total: (prev?.total ?? 0) + o.grandTotal,
            count: (prev?.count ?? 0) + 1,
          );
        }
        final topShops = shopMap.entries.toList()
          ..sort((a, b) => b.value.total.compareTo(a.value.total));

        // Group by Product Name
        final Map<String, ({int qty, double total})> productMap = {};
        for (final o in activeOrders) {
          for (final item in o.items) {
            final prev = productMap[item.name];
            productMap[item.name] = (
              qty: (prev?.qty ?? 0) + item.qty,
              total: (prev?.total ?? 0) + item.amount,
            );
          }
        }
        final topProducts = productMap.entries.toList()
          ..sort((a, b) => b.value.qty.compareTo(a.value.qty));

        return Scaffold(
          backgroundColor: AppColors.background,
          body: Column(
            children: [
              DistributorHeader(
                title: 'Sales Analytics',
                subtitle:
                    '${c.totalOrders} active orders  •  ${deliveredOrders.length} delivered',
                trailing: const AgencyStatusPill(),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () => c.loadData(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
                    children: [
                      _buildStatTile(
                        'Total Order Value',
                        formatInr(c.totalOrderValue),
                        'Across ${c.totalOrders} active orders',
                        Icons.payments_outlined,
                        DColors.green,
                      ),
                      const SizedBox(height: 12),
                      _buildStatTile(
                        'Delivered Revenue',
                        formatInr(deliveredValue),
                        '${deliveredOrders.length} completed deliveries',
                        Icons.verified_outlined,
                        AppColors.primary,
                      ),
                      const SizedBox(height: 12),
                      _buildStatTile(
                        prev30d > 0 ? '30-Day Growth' : 'Last 30 Days Volume',
                        growthLabel,
                        prev30d > 0
                            ? 'vs previous 30 days (${formatInr(prev30d)})'
                            : 'Active order volume in last 30 days',
                        Icons.trending_up_rounded,
                        growthColor,
                      ),
                      const SizedBox(height: 26),
                      const SectionTitle('Top Performing Shops'),
                      const SizedBox(height: 12),
                      if (topShops.isEmpty)
                        const DCard(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: Text(
                                'No active shopkeeper orders yet',
                                style: TextStyle(color: AppColors.textMuted),
                              ),
                            ),
                          ),
                        )
                      else
                        ...topShops.take(5).toList().asMap().entries.map((entry) {
                          final rank = entry.key + 1;
                          final shop = entry.value;
                          return DCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: rank == 1
                                      ? const Color(0xFFFEF3C7)
                                      : DColors.chipBg,
                                  child: Text(
                                    '#$rank',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: rank == 1
                                          ? DColors.amber
                                          : AppColors.primary,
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
                                        shop.key,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14.5,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${shop.value.count} ${shop.value.count == 1 ? 'order' : 'orders'}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatInr(shop.value.total),
                                  style: const TextStyle(
                                    color: DColors.green,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      const SizedBox(height: 20),
                      const SectionTitle('Top Ordered Products'),
                      const SizedBox(height: 12),
                      if (topProducts.isEmpty)
                        const DCard(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: Text(
                                'No product sales recorded yet',
                                style: TextStyle(color: AppColors.textMuted),
                              ),
                            ),
                          ),
                        )
                      else
                        ...topProducts
                            .take(5)
                            .toList()
                            .asMap()
                            .entries
                            .map((entry) {
                          final rank = entry.key + 1;
                          final prod = entry.value;
                          return DCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: DColors.chipBg,
                                  child: Text(
                                    '#$rank',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: AppColors.primary,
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
                                        prod.key,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${prod.value.qty} units ordered',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatInr(prod.value.total),
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatTile(
    String label,
    String value,
    String subtitle,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
