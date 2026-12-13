import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../../../../core/design_system.dart';
import '../../../../shared/widgets/app_network_image.dart';
import '../../../../shared/widgets/app_notification.dart';
import '../../../shop/domain/entities/product_entity.dart';
import '../../../shop/presentation/controllers/shop_controller.dart';
import '../../../cart/presentation/controllers/cart_controller.dart';
import '../wishlist_controller.dart';

class WishlistPage extends StatefulWidget {
  final bool isTab;
  const WishlistPage({super.key, this.isTab = false});

  @override
  State<WishlistPage> createState() => _WishlistPageState();
}

class _WishlistPageState extends State<WishlistPage> {
  final WishlistController _wishlistController = WishlistController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final shopProducts = context.read<ShopController>().searchResults;
      _wishlistController.syncWithCatalog(shopProducts);
    });
  }

  void _removeFromWishlist(String id) {
    _wishlistController.remove(id);
    AppNotification.showSuccess(
      context,
      'Removed from Wishlist',
      isTab: widget.isTab,
    );
  }

  Future<void> _addToCart(Product product) async {
    final cartController = context.read<CartController>();
    try {
      await cartController.addToCart(product.id, quantity: 1);
      if (mounted) {
        AppNotification.showAddedToCart(
          context,
          productName: product.name,
          priceInfo: '₹${product.price} / ${product.unit}',
          isTab: widget.isTab,
        );
      }
    } catch (e) {
      if (mounted) {
        AppNotification.showError(
          context,
          'Could not add to cart: $e',
          isTab: widget.isTab,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: !widget.isTab,
        leading: widget.isTab
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
        title: const Text('My Wishlist', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true,
      ),
      body: AnimatedBuilder(
        animation: _wishlistController,
        builder: (context, _) {
          final wishlistItems = _wishlistController.items;
          if (wishlistItems.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.favorite_outline_rounded, size: 80, color: AppColors.textMuted.withOpacity(0.4)),
                  const SizedBox(height: AppSpacing.md),
                  const Text('Your Wishlist is Empty', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary)),
                  const SizedBox(height: 4),
                  const Text('Tap the heart icon on any product to save it here.', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ).animate().fadeIn(duration: 400.ms);
          }
          return GridView.builder(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              (widget.isTab ? 120 : AppSpacing.lg) + MediaQuery.of(context).padding.bottom,
            ),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: AppSpacing.md,
              mainAxisSpacing: AppSpacing.md,
              childAspectRatio: 0.65,
            ),
            itemCount: wishlistItems.length,
            itemBuilder: (context, index) {
              final product = wishlistItems[index];
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    boxShadow: AppShadows.soft,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Container(
                                color: AppColors.background,
                                child: product.imageUrl != null
                                    ? AppNetworkImage(imageUrl: product.imageUrl!, fit: BoxFit.cover)
                                    : const Icon(Icons.shopping_basket_rounded, size: 40, color: AppColors.textMuted),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.category.toUpperCase(),
                                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.textMuted),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    product.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                                  ),
                                  Text(
                                    '${product.unit} | ${product.shopName ?? "Local Shop"}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '₹${product.price}',
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.primary),
                                      ),
                                      GestureDetector(
                                        onTap: () => _addToCart(product),
                                        child: Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                                          child: const Icon(Icons.add_shopping_cart_rounded, color: Colors.white, size: 16),
                                        ),
                                      )
                                    ],
                                  )
                                ],
                              ),
                            )
                          ],
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: () => _removeFromWishlist(product.id),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: Colors.white.withOpacity(0.9), shape: BoxShape.circle),
                              child: const Icon(Icons.favorite_rounded, color: AppColors.error, size: 16),
                            ),
                          ),
                        )
                      ],
                    ),
                  ),
                ).animate().fadeIn(delay: (index * 100).ms).scale(begin: const Offset(0.95, 0.95));
            },
          );
        },
      ),
    );
  }
}
