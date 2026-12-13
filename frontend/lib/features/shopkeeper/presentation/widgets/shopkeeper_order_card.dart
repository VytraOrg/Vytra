import 'package:flutter/material.dart';
import '../../../../core/design_system.dart';
import '../../../orders/domain/order_model.dart';

class ShopkeeperOrderCard extends StatefulWidget {
  final OrderModel order;
  final Future<void> Function(String orderId, String nextStatus) onUpdateStatus;
  final void Function(OrderModel order) onViewDetails;
  final String Function(DateTime) formatTimeAgo;
  final Color Function(String) getStatusColor;

  const ShopkeeperOrderCard({
    super.key,
    required this.order,
    required this.onUpdateStatus,
    required this.onViewDetails,
    required this.formatTimeAgo,
    required this.getStatusColor,
  });

  @override
  State<ShopkeeperOrderCard> createState() => _ShopkeeperOrderCardState();
}

class _ShopkeeperOrderCardState extends State<ShopkeeperOrderCard> {
  bool _isExpanded = false;
  bool _isUpdating = false;

  String _formatAddress(dynamic addr) {
    if (addr == null) return 'No delivery address provided';
    if (addr is Map) {
      final street = addr['street']?.toString() ?? '';
      final city = addr['city']?.toString() ?? '';
      final state = addr['state']?.toString() ?? '';
      final zip = addr['zipCode']?.toString() ?? addr['zip']?.toString() ?? '';
      final parts = [street, city, state, zip].where((s) => s.isNotEmpty).toList();
      return parts.isEmpty ? 'No delivery address provided' : parts.join(', ');
    }
    return addr.toString();
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'Placed':
        return Icons.shopping_bag_outlined;
      case 'Processing':
        return Icons.sync_rounded;
      case 'Dispatched':
        return Icons.local_shipping_outlined;
      case 'Delivered':
        return Icons.check_circle_outline_rounded;
      default:
        return Icons.info_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final statusColor = widget.getStatusColor(order.status);

    final String orderId = order.id;
    final String displayId = orderId.length >= 6
        ? orderId.substring(orderId.length - 6).toUpperCase()
        : orderId.toUpperCase();

    String actionLabel = '';
    String nextStatus = '';
    Color actionColor = AppColors.primary;
    IconData actionIcon = Icons.check_rounded;
    if (order.status == 'Placed') {
      actionLabel = 'Accept Order';
      nextStatus = 'Processing';
      actionColor = AppColors.freshGreen;
      actionIcon = Icons.check_rounded;
    } else if (order.status == 'Processing') {
      actionLabel = 'Mark as Dispatched';
      nextStatus = 'Dispatched';
      actionColor = AppColors.skyBlue;
      actionIcon = Icons.local_shipping_outlined;
    } else if (order.status == 'Dispatched') {
      actionLabel = 'Mark as Delivered';
      nextStatus = 'Delivered';
      actionColor = AppColors.freshGreen;
      actionIcon = Icons.check_circle_outline_rounded;
    }

    final customerName = order.customerInfo?['name'] ?? 'Unknown Customer';
    final customerPhone = order.customerInfo?['phone'] ?? 'No phone number';
    final customerEmail = order.customerInfo?['email'] ?? 'No email';
    final timeStr = widget.formatTimeAgo(order.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: order.status == 'Placed'
              ? AppColors.citrusOrange.withValues(alpha: 0.4)
              : AppColors.primaryLight.withValues(alpha: 0.5),
          width: order.status == 'Placed' ? 1.5 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_getStatusIcon(order.status), color: statusColor, size: 16),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '#$displayId',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  order.status,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        customerName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 12, color: AppColors.textMuted),
                const SizedBox(width: 4),
                Text(
                  timeStr,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                const SizedBox(width: AppSpacing.md),
                const Icon(Icons.shopping_basket_outlined, size: 12, color: AppColors.textMuted),
                const SizedBox(width: 4),
                Text(
                  '${order.items.length} item${order.items.length != 1 ? 's' : ''}',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                const Spacer(),
                Text(
                  '₹${order.totalAmount.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (actionLabel.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isUpdating
                      ? null
                      : () async {
                          setState(() => _isUpdating = true);
                          try {
                            await widget.onUpdateStatus(order.id, nextStatus);
                          } finally {
                            if (mounted) setState(() => _isUpdating = false);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: actionColor,
                    disabledBackgroundColor: actionColor.withValues(alpha: 0.5),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    elevation: 0,
                  ),
                  icon: _isUpdating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Icon(actionIcon, color: Colors.white, size: 18),
                  label: Text(
                    _isUpdating ? 'Updating...' : actionLabel,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          const Divider(height: 1, thickness: 1),
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(AppRadius.lg),
              bottomRight: Radius.circular(AppRadius.lg),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isExpanded ? 'Hide Details' : 'View Order Details',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  Icon(
                    _isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: _buildExpandedContent(
              order: order,
              customerPhone: customerPhone,
              customerEmail: customerEmail,
            ),
            crossFadeState: _isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 250),
          ),
        ],
      ),
    );
  }

  Widget _buildExpandedContent({
    required OrderModel order,
    required String customerPhone,
    required String customerEmail,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.primaryLight, width: 1)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionLabel('Customer & Delivery'),
          const SizedBox(height: 8),
          _buildInfoRow(Icons.person_outline_rounded, customerPhone.isNotEmpty ? customerPhone : 'No phone'),
          const SizedBox(height: 6),
          _buildInfoRow(Icons.email_outlined, customerEmail.isNotEmpty ? customerEmail : 'No email'),
          const SizedBox(height: 6),
          _buildInfoRow(Icons.location_on_outlined, _formatAddress(order.deliveryAddress)),
          const SizedBox(height: 16),
          _buildSectionLabel('Items Ordered'),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryLight.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              children: [
                ...order.items.map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          style: const TextStyle(fontSize: 12, color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${item.quantity} × ₹${item.price.toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 52,
                        child: Text(
                          '₹${(item.quantity * item.price).toStringAsFixed(0)}',
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                )),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary)),
                    Text(
                      '₹${order.totalAmount.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: AppColors.primary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => widget.onViewDetails(order),
              icon: const Icon(Icons.receipt_long_outlined, size: 14),
              label: const Text('Full Receipt', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.bold,
        color: AppColors.textMuted,
        letterSpacing: 0.8,
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class PlacedDistributorOrderCard extends StatelessWidget {
  final OrderModel order;
  final Color statusColor;
  final String formattedTime;
  final VoidCallback onTap;

  const PlacedDistributorOrderCard({
    super.key,
    required this.order,
    required this.statusColor,
    required this.formattedTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shortId = order.id.length > 6
        ? order.id.substring(order.id.length - 6).toUpperCase()
        : order.id.toUpperCase();
    final itemsSummary = order.items.map((it) => '${it.quantity}x ${it.name}').join(', ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: AppShadows.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Order #$shortId",
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.textPrimary),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    order.status,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              itemsSummary.isNotEmpty ? itemsSummary : "${order.items.length} items",
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formattedTime,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                Text(
                  "₹${order.totalAmount.toStringAsFixed(2)}",
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.primary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

