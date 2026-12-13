import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../../../../core/design_system.dart';
import '../../../orders/presentation/controllers/order_controller.dart';
import '../../../orders/presentation/screens/orders_page.dart';
import '../controllers/cart_controller.dart';
import '../../../../core/services/live_order_tracking_service.dart';
import '../../../../shared/widgets/app_notification.dart';
import '../../domain/cart_model.dart';
import '../widgets/cart_recommendation_section.dart';

class CartPage extends StatefulWidget {
  final bool isTab;
  final VoidCallback? onGoShopping;
  const CartPage({super.key, this.isTab = false, this.onGoShopping});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CartController>().fetchCart();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cartController = context.watch<CartController>();
    final cart = cartController.cart;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.isTab,
        title: const Text("My Cart"),
        centerTitle: true,
        actions: [
          if (cart != null && cart.items.isNotEmpty)
            TextButton.icon(
              onPressed: () => _confirmDiscardCart(context),
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 18),
              label: const Text(
                "Discard",
                style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
      body: cartController.isLoading && cart == null
          ? const Center(child: CircularProgressIndicator())
          : cart == null || cart.items.isEmpty
              ? _buildEmptyCart()
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
                            child: Column(
                              children: cart.items.asMap().entries.map((entry) {
                                return _buildCartItem(context, entry.value, entry.key);
                              }).toList(),
                            ),
                          ),
                          CartRecommendationSection(
                            cartProductIds: cart.items.map((it) => it.productId).toList(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                      ),
                    ),
                    _buildCheckoutSection(context, cart),
                  ],
                ),
    );
  }

  Future<void> _confirmDiscardCart(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Discard Cart?"),
        content: const Text("This will remove all items from your cart."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Discard", style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final cartController = context.read<CartController>();
    final success = await cartController.clearCart();
    if (!mounted) return;
    if (success) {
      AppNotification.showSuccess(context, "Cart discarded", isTab: widget.isTab);
    } else {
      AppNotification.showError(
        context,
        cartController.error ?? "Failed to discard cart.",
        isTab: widget.isTab,
      );
    }
  }

  Widget _buildEmptyCart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 80, color: AppColors.textMuted.withValues(alpha: 0.4)),
          const SizedBox(height: AppSpacing.lg),
          const Text("Your cart is empty", style: TextStyle(fontSize: 18, color: AppColors.textSecondary)),
          const SizedBox(height: AppSpacing.md),
          ElevatedButton(
            onPressed: () {
              if (widget.onGoShopping != null) {
                widget.onGoShopping!();
              } else if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
            child: const Text("Go Shopping"),
          ),
        ],
      ),
    );
  }

  Widget _buildCartItem(BuildContext context, CartItemModel item, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.soft,
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Icon(Icons.shopping_bag_outlined, color: AppColors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text("₹${item.price} per unit", style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
          Row(
            children: [
              _buildQtyBtn(Icons.remove, () {
                if (item.quantity > 1) {
                  context.read<CartController>().addToCart(item.productId, quantity: -1);
                } else {
                  context.read<CartController>().removeFromCart(item.productId);
                }
              }),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text("${item.quantity}", style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              _buildQtyBtn(Icons.add, () {
                context.read<CartController>().addToCart(item.productId, quantity: 1);
              }),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: (index * 50).ms).slideX(begin: 0.05);
  }

  Widget _buildQtyBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Icon(icon, size: 16, color: AppColors.primary),
      ),
    );
  }

  Widget _buildCheckoutSection(BuildContext context, dynamic cart) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        widget.isTab ? (115 + bottomInset) : (AppSpacing.xl + bottomInset),
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.6), width: 1.2),
        boxShadow: AppShadows.premium,
      ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cart.discountAmount > 0) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Subtotal", style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                Text("₹${cart.subtotal.toStringAsFixed(2)}", style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    cart.appliedOffers.isNotEmpty
                        ? "Offer (${cart.appliedOffers.map((o) => o.title).join(', ')})"
                        : "Offer Discount",
                    style: const TextStyle(color: AppColors.success, fontSize: 14, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  "-₹${cart.discountAmount.toStringAsFixed(2)}",
                  style: const TextStyle(color: AppColors.success, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Total Amount", style: TextStyle(color: AppColors.textSecondary, fontSize: 16)),
              Text("₹${cart.totalAmount.toStringAsFixed(2)}", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton(
            onPressed: () async {
              final orderController = context.read<OrderController>();
              final success = await orderController.placeOrder({
                'address': '123 Green Valley, Sector 5, Kolkata',
              });
              if (success && mounted) {
                final latestOrder = orderController.lastCreatedOrder ??
                    (orderController.orders.isNotEmpty ? orderController.orders.first : null);
                if (latestOrder != null) {
                  context.read<LiveOrderTrackingService>().startTracking(latestOrder);
                }
                context.read<CartController>().fetchCart(); // Clear local cart
                _showOrderSuccess(context);
              } else if (mounted) {
                AppNotification.showError(
                  context,
                  orderController.error ?? 'Could not place order. Please try again.',
                  isTab: widget.isTab,
                );
              }
            },
            child: context.watch<OrderController>().isLoading
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text("Checkout Now"),
          ),
        ],
      ),
    );
  }

  void _showOrderSuccess(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 100),
            const SizedBox(height: 20),
            const Text("Order Placed!", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text("Your items are on their way to you.", textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context); // Close sheet
                if (widget.isTab && widget.onGoShopping != null) {
                  widget.onGoShopping!();
                } else if (!widget.isTab && Navigator.canPop(context)) {
                  Navigator.pop(context);
                }
                Navigator.push(context, MaterialPageRoute(builder: (_) => const OrdersPage()));
              },
              child: const Text("Track Order"),
            ),
          ],
        ),
      ),
    );
  }
}