import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../../../../core/design_system.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../../auth/presentation/screens/welcome_screen.dart';
import '../../../distributor/presentation/screens/distributor_list.dart';
import '../../../auth/presentation/screens/verification_page.dart';
import '../../../shop/data/shop_model.dart';
import '../../../shop/data/product_model.dart';
import '../../../orders/domain/order_model.dart';
import '../../../orders/presentation/screens/order_details_page.dart';
import 'inventory_page.dart';
import 'analytics_page.dart';
import '../../../../shared/widgets/floating_pill_nav_bar.dart';

class ShopkeeperDash extends StatefulWidget {
  final ShopModel? initialShop;
  const ShopkeeperDash({super.key, this.initialShop});

  @override
  State<ShopkeeperDash> createState() => _ShopkeeperDashState();
}

class _ShopkeeperDashState extends State<ShopkeeperDash> {
  int _currentIndex = 0;
  String _selectedStatusFilter = 'All';
  bool _showDistributorOrders = false;
  bool _isShopOpen = true;
  ShopModel? _myShop;
  bool _isLoadingShop = true;

  List<ProductModel> _products = [];
  List<OrderModel> _orders = [];
  List<OrderModel> _distributorOrders = [];
  Map<String, dynamic>? _activeOffer;
  bool _isLoadingOrders = true;

  double _revenue = 0.0;
  int _totalOrdersCount = 0;
  int _pendingOrdersCount = 0;
  int _lowStockCount = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialShop != null) {
      _myShop = widget.initialShop;
      _isShopOpen = widget.initialShop!.status == 'Open';
      _isLoadingShop = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDashboardData(skipShopFetch: widget.initialShop != null);
    });
  }

  Future<void> _loadDashboardData({bool skipShopFetch = false}) async {
    setState(() {
      if (!skipShopFetch || _myShop == null) {
        _isLoadingShop = true;
      }
      _isLoadingOrders = true;
    });

    try {
      final apiClient = context.read<ApiClient>();
      
      // 1. Fetch current shop details only if not already provided
      ShopModel myShop;
      if (skipShopFetch && _myShop != null) {
        myShop = _myShop!;
      } else {
        final shopResponse = await apiClient.get('/shops/my');
        myShop = ShopModel.fromJson(Map<String, dynamic>.from(shopResponse));
      }
      
      setState(() {
        _myShop = myShop;
        _isShopOpen = myShop.status == 'Open';
        _isLoadingShop = false;
      });

      // 2. Fetch products, incoming orders, placed distributor orders, and offers
      final productsFuture = apiClient.get('/products?shopId=${myShop.id}&limit=100');
      final ordersFuture = apiClient.get('/orders/my-shop');
      final offersFuture = apiClient.get('/offers/my').catchError((_) => []);
      final myPlacedOrdersFuture = apiClient.get('/orders/my').catchError((_) => []);

      final results = await Future.wait([productsFuture, ordersFuture, offersFuture, myPlacedOrdersFuture]);

      // Parse products
      final productsResponse = results[0];
      final List<dynamic> productItems = productsResponse is Map
          ? (productsResponse['items'] as List? ?? [])
          : (productsResponse as List? ?? []);
      final products = productItems.map((e) => ProductModel.fromJson(Map<String, dynamic>.from(e))).toList();

      // Parse orders
      final ordersResponse = results[1];
      final List<dynamic> orderItems = ordersResponse is List
          ? ordersResponse
          : (ordersResponse is Map ? (ordersResponse['items'] as List? ?? []) : []);
      final orders = orderItems.map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e))).toList();

      // Parse active offer
      final offersResponse = results[2];
      Map<String, dynamic>? activeOffer;
      if (offersResponse is List) {
        for (final raw in offersResponse) {
          if (raw is Map && raw['isActive'] == true) {
            activeOffer = Map<String, dynamic>.from(raw);
            break;
          }
        }
      }

      // Parse placed distributor orders
      final placedResponse = results[3];
      final List<dynamic> placedItems = placedResponse is List
          ? placedResponse
          : (placedResponse is Map ? (placedResponse['items'] as List? ?? []) : []);
      final distributorOrders = placedItems.map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e))).toList();

      setState(() {
        _products = products;
        _orders = orders;
        _distributorOrders = distributorOrders;
        _activeOffer = activeOffer;

        // Calculate Stats
        _revenue = orders
            .where((o) => o.status == 'Delivered')
            .fold(0.0, (sum, o) => sum + o.totalAmount);

        _totalOrdersCount = orders.length;

        _pendingOrdersCount = orders
            .where((o) => o.status == 'Placed' || o.status == 'Processing' || o.status == 'Dispatched')
            .length;

        _lowStockCount = products.where((p) => p.stockQuantity < 10).length;

        _isLoadingOrders = false;
      });
    } catch (e) {
      debugPrint('Error loading dashboard data: $e');
      setState(() {
        _isLoadingShop = false;
        _isLoadingOrders = false;
      });
    }
  }

  Future<void> _toggleShopStatus() async {
    if (_myShop == null) return;

    final newStatus = !_isShopOpen ? 'Open' : 'Closed';
    setState(() {
      _isShopOpen = !_isShopOpen;
    });

    try {
      final apiClient = context.read<ApiClient>();
      await apiClient.put('/shops/my/status', {'status': newStatus});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Shop is now ${newStatus.toUpperCase()} to customers'),
          duration: const Duration(seconds: 2),
          backgroundColor: newStatus == 'Open' ? AppColors.freshGreen : AppColors.error,
        ),
      );
      _loadDashboardData(); // Reload to sync state
    } catch (e) {
      debugPrint('Error toggling shop status: $e');
      setState(() {
        _isShopOpen = !_isShopOpen; // Revert
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update shop status: ${e.toString()}'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _updateOrderStatus(String orderId, String nextStatus) async {
    try {
      final apiClient = context.read<ApiClient>();
      await apiClient.put('/orders/$orderId/status', {'status': nextStatus});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order status updated to $nextStatus'),
          backgroundColor: AppColors.freshGreen,
        ),
      );
      _loadDashboardData(); // Refresh order details
    } catch (e) {
      debugPrint('Error updating order status: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update status: ${e.toString()}'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Color _getVerificationColor(String? status) {
    switch (status) {
      case 'Verified':
        return AppColors.freshGreen;
      case 'Pending':
        return AppColors.warning;
      case 'Rejected':
        return AppColors.error;
      default:
        return AppColors.textMuted;
    }
  }

  String _getFormattedTimeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  IconData _getOrderStatusIcon(String status) {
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

  Color _getOrderStatusColor(String status) {
    switch (status) {
      case 'Placed':
        return AppColors.citrusOrange;
      case 'Processing':
        return AppColors.accent;
      case 'Dispatched':
        return AppColors.skyBlue;
      case 'Delivered':
        return AppColors.freshGreen;
      default:
        return AppColors.error;
    }
  }

  List<Map<String, dynamic>> _getNotifications() {
    final List<Map<String, dynamic>> list = [];
    
    // Add pending orders
    final pending = _orders.where((o) => o.status == 'Placed').toList();
    for (final order in pending) {
      list.add({
        'title': 'New order received (ID: ${order.id.substring(order.id.length - 6).toUpperCase()})',
        'time': _getFormattedTimeAgo(order.createdAt),
        'unread': true,
      });
    }
    
    // Add low stock alerts
    final lowStock = _products.where((p) => p.stockQuantity < 10).toList();
    for (final p in lowStock) {
      list.add({
        'title': 'Low stock warning: ${p.name} (${p.stockQuantity} remaining)',
        'time': 'Check stock',
        'unread': false,
      });
    }

    if (_myShop?.verificationStatus == 'Pending') {
      list.add({
        'title': 'Shop verification is currently under review',
        'time': 'Reviewing',
        'unread': true,
      });
    } else if (_myShop?.verificationStatus == 'Rejected') {
      final reason = _myShop?.verificationRejectedReason;
      list.add({
        'title': 'Shop verification rejected: ${reason ?? 'Please re-upload documents.'}',
        'time': 'Action needed',
        'unread': true,
      });
    }

    if (list.isEmpty) {
      list.add({
        'title': 'No new notifications',
        'time': 'Now',
        'unread': false,
      });
    }
    
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final authController = Provider.of<AuthController>(context);

    // Dynamic Navigation Page mapping
    final List<Widget> pages = [
      _buildDashboardTab(context, authController),
      _buildOrdersTab(),
      InventoryPage(
        shopId: _myShop?.id,
        initialProducts: _products,
        onBack: () => setState(() => _currentIndex = 0),
      ),
      AnalyticsPage(
        orders: _orders,
        products: _products,
        onBack: () => setState(() => _currentIndex = 0),
      ),
      _buildProfileTab(context, authController),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          _isLoadingShop && _myShop == null
              ? const Center(child: CircularProgressIndicator())
              : IndexedStack(
                  index: _currentIndex,
                  children: pages,
                ),
          Positioned.fill(
            child: FloatingNavBlurOverlay(
              navBar: _buildBottomNavigationBar(),
            ),
          ),
        ],
      ),
    );
  }

  // --- TAB 0: DASHBOARD CONTENT ---
  Widget _buildDashboardTab(BuildContext context, AuthController authController) {
    final user = authController.currentUser;
    final businessName = _myShop?.name ?? user?.businessName ?? 'Your Store';

    return RefreshIndicator(
      color: AppColors.primary,
      edgeOffset: MediaQuery.of(context).padding.top,
      onRefresh: _loadDashboardData,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          // 1. Hero Header Section
          SliverToBoxAdapter(
            child: Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + AppSpacing.sm,
                bottom: AppSpacing.xl,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(AppRadius.xxl),
                  bottomRight: Radius.circular(AppRadius.xxl),
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    right: -30,
                    top: -20,
                    child: Opacity(
                      opacity: 0.08,
                      child: const Icon(Icons.storefront_rounded, size: 220, color: Colors.white),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildDashboardHeader(context, businessName),
                      const SizedBox(height: AppSpacing.md),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                        child: _buildWelcomeGreeting(user?.name ?? 'Merchant'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 2. Scrollable Dashboard Content
          SliverPadding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // 3. Analytics Cards Grid
                _buildAnalyticsGrid(),
                const SizedBox(height: AppSpacing.lg),

                // 4. Quick Actions
                _buildSectionHeader("Quick Actions"),
                const SizedBox(height: AppSpacing.sm),
                _buildQuickActionsRow(context),
                if (_activeOffer != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _buildActiveOfferCard(),
                ],
                const SizedBox(height: AppSpacing.xl),

                // 5. Sales Analytics Weekly Chart
                _buildSectionHeader("Sales Analytics"),
                const SizedBox(height: AppSpacing.sm),
                _buildWeeklySalesChart(),
                const SizedBox(height: AppSpacing.xl),

                // 6. Order Overview Progress Tracker
                _buildSectionHeader("Order Status Overview"),
                const SizedBox(height: AppSpacing.sm),
                _buildOrderOverviewTracker(),
                const SizedBox(height: AppSpacing.xl),

                // 7. Management Tools Grid
                _buildSectionHeader("Store Management"),
                const SizedBox(height: AppSpacing.sm),
                _buildManagementToolsGrid(context),
                const SizedBox(height: AppSpacing.xl),

                // 8. Smart Alerts Banner Section
                _buildSectionHeader("Smart Alerts & Insights"),
                const SizedBox(height: AppSpacing.sm),
                _buildSmartAlertsSection(context),
                const SizedBox(height: AppSpacing.xl),

                // 9. Recent Activity Timeline
                _buildSectionHeader("Recent Activity"),
                const SizedBox(height: AppSpacing.sm),
                _buildRecentActivityTimeline(),
                const SizedBox(height: 90),
              ]),
            ),
          ),
          ],
        ),
      ),
    );
  }

  // --- DASHBOARD SUB-WIDGETS ---
  Widget _buildDashboardHeader(BuildContext context, String businessName) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                businessName,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Row(
            children: [
              // Notification Icon with Badge
              GestureDetector(
                onTap: () => _showNotificationsBottomSheet(context),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 20),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: AppColors.citrusOrange,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _getNotifications().where((n) => n['unread'] == true).length.toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // Circle Avatar for Shop Logo
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.accent,
                child: Text(
                  businessName.substring(0, 1).toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeGreeting(String merchantName) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Welcome back 👋", 
              style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 2),
            Text(
              merchantName,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ],
        ),
        // Toggleable Shop Status Indicator Pill
        GestureDetector(
          onTap: _toggleShopStatus,
          child: AnimatedContainer(
            duration: 300.ms,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _isShopOpen ? AppColors.freshGreen : AppColors.error,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: (_isShopOpen ? AppColors.freshGreen : AppColors.error).withOpacity(0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  _isShopOpen ? "OPEN" : "CLOSED",
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                ),
              ],
            ),
          ),
        ).animate().scale(delay: 200.ms, duration: 300.ms, curve: Curves.easeOutBack),
      ],
    );
  }

  Widget _buildAnalyticsGrid() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: AppSpacing.md,
      mainAxisSpacing: AppSpacing.md,
      childAspectRatio: 1.35,
      children: [
        _buildStatCard(
          "Revenue",
          "₹${_revenue.toStringAsFixed(0)}",
          "Total sales",
          Icons.payments_outlined,
          AppColors.freshGreen,
          true,
        ),
        _buildStatCard(
          "Total Orders",
          "$_totalOrdersCount Orders",
          "All-time",
          Icons.inventory_2_outlined,
          AppColors.primary,
          true,
          onTap: () {
            Future.delayed(Duration.zero, () {
              if (mounted) {
                setState(() {
                  _currentIndex = 1;
                });
              }
            });
          },
        ),
        _buildStatCard(
          "Pending Orders",
          "$_pendingOrdersCount",
          "Action needed",
          Icons.pending_actions_rounded,
          AppColors.citrusOrange,
          false,
          onTap: () {
            Future.delayed(Duration.zero, () {
              if (mounted) {
                setState(() {
                  _currentIndex = 1;
                });
              }
            });
          },
        ),
        _buildStatCard(
          "Low Stock",
          "$_lowStockCount Items",
          "Reorder soon",
          Icons.warning_amber_rounded,
          AppColors.error,
          false,
          isAlert: _lowStockCount > 0,
          onTap: () {
            Future.delayed(Duration.zero, () {
              if (mounted) {
                setState(() {
                  _currentIndex = 2;
                });
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    String trendText,
    IconData icon,
    Color accentColor,
    bool isPositiveTrend, {
    bool isAlert = false,
    VoidCallback? onTap,
  }) {
    final Widget card = Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.soft,
        border: Border.all(color: isAlert ? AppColors.error.withOpacity(0.2) : Colors.transparent, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: accentColor, size: 18),
              ),
              // Trend badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: isAlert 
                      ? AppColors.error.withOpacity(0.1) 
                      : (isPositiveTrend ? AppColors.freshGreen.withOpacity(0.1) : AppColors.textMuted.withOpacity(0.1)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  trendText,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: isAlert 
                        ? AppColors.error 
                        : (isPositiveTrend ? AppColors.freshGreen : AppColors.textSecondary),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: card,
        ),
      );
    }
    return card;
  }

  Widget _buildSectionHeader(String title) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Container(
            height: 1,
            color: AppColors.primaryLight.withOpacity(0.5),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionsRow(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildQuickActionBtn("Add Product", Icons.add_circle_outline_rounded, () async {
            await Navigator.push(context, MaterialPageRoute(builder: (context) => InventoryPage(shopId: _myShop?.id)));
            _loadDashboardData();
          }),
          _buildQuickActionBtn("New Order", Icons.post_add_rounded, () {
            setState(() {
              _currentIndex = 1; // Switch to Orders Tab
            });
          }),
          _buildQuickActionBtn("Manage Stock", Icons.grid_view_rounded, () async {
            await Navigator.push(context, MaterialPageRoute(builder: (context) => InventoryPage(shopId: _myShop?.id)));
            _loadDashboardData();
          }),
          _buildQuickActionBtn("Create Offer", Icons.local_offer_outlined, () {
            _showCreateOfferBottomSheet(context);
          }),
        ],
      ),
    );
  }

  Widget _buildQuickActionBtn(String label, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: AppShadows.soft,
              border: Border.all(color: AppColors.primaryLight.withOpacity(0.6), width: 1.2),
            ),
            child: Icon(icon, color: AppColors.primary, size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklySalesChart() {
    final today = DateTime.now();
    final List<double> weeklyData = List.filled(7, 0.0);
    final List<String> days = [];
    final List<String> daysShort = ["M", "T", "W", "T", "F", "S", "S"];

    for (int i = 6; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      days.add(daysShort[day.weekday - 1]);

      final dailyTotal = _orders
          .where((o) =>
              o.status == 'Delivered' &&
              o.createdAt.year == day.year &&
              o.createdAt.month == day.month &&
              o.createdAt.day == day.day)
          .fold(0.0, (sum, o) => sum + o.totalAmount);
      weeklyData[6 - i] = dailyTotal;
    }

    final maxDailyTotal = weeklyData.reduce((a, b) => a > b ? a : b);
    final totalWeeklySales = weeklyData.fold(0.0, (sum, val) => sum + val);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Weekly Revenue", style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text("₹${totalWeeklySales.toStringAsFixed(0)}", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.textPrimary)),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.freshGreen.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.arrow_upward_rounded, color: AppColors.freshGreen, size: 12),
                    const SizedBox(width: 4),
                    Text("Live Data", style: TextStyle(color: AppColors.freshGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Chart bar row
          SizedBox(
            height: 120,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (index) {
                final heightFactor = maxDailyTotal > 0 ? (weeklyData[index] / maxDailyTotal) : 0.0;
                return Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      width: 14,
                      height: 80 * (heightFactor > 0 ? heightFactor : 0.05), // Show a tiny indicator even if 0
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.accent, AppColors.primary],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      days[index],
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                    ),
                  ],
                );
              }),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              const Icon(Icons.insights_rounded, color: AppColors.accent, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Recent sales total ₹${totalWeeklySales.toStringAsFixed(0)} over the last 7 days across all delivered orders.",
                  style: TextStyle(color: AppColors.textSecondary.withOpacity(0.9), fontSize: 11, height: 1.4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrderOverviewTracker() {
    final placedCount = _orders.where((o) => o.status == 'Placed').length.toString();
    final processingCount = _orders.where((o) => o.status == 'Processing').length.toString();
    final dispatchedCount = _orders.where((o) => o.status == 'Dispatched').length.toString();
    final deliveredCount = _orders.where((o) => o.status == 'Delivered').length.toString();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildTrackerNode("Placed", placedCount, Icons.pending_actions_rounded, AppColors.citrusOrange),
              _buildTrackerLine(AppColors.citrusOrange),
              _buildTrackerNode("Processing", processingCount, Icons.sync_rounded, AppColors.accent),
              _buildTrackerLine(AppColors.accent),
              _buildTrackerNode("Dispatched", dispatchedCount, Icons.local_shipping_outlined, AppColors.skyBlue),
              _buildTrackerLine(AppColors.skyBlue),
              _buildTrackerNode("Delivered", deliveredCount, Icons.task_alt_rounded, AppColors.freshGreen),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrackerNode(String label, String count, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 6),
        Text(
          count,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildTrackerLine(Color color) {
    return Expanded(
      child: Container(
        height: 2,
        color: color.withOpacity(0.3),
        margin: const EdgeInsets.only(bottom: 24),
      ),
    );
  }

  Widget _buildManagementToolsGrid(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: AppSpacing.md,
      mainAxisSpacing: AppSpacing.md,
      childAspectRatio: 1.15,
      children: [
        _buildMenuCard(
          Icons.inventory_2_rounded,
          "Manage Stock",
          AppColors.primary,
          badgeText: "$_lowStockCount Low",
          badgeColor: _lowStockCount > 0 ? AppColors.error : AppColors.freshGreen,
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (context) => InventoryPage(shopId: _myShop?.id)));
            _loadDashboardData();
          },
        ),
        _buildMenuCard(
          Icons.local_shipping_rounded,
          "Distributors",
          AppColors.secondary,
          badgeText: "New",
          badgeColor: AppColors.freshGreen,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => DistributorList())),
        ),
        _buildMenuCard(
          Icons.bar_chart_rounded,
          "Sales Report",
          AppColors.organicAmber,
          badgeText: "Real-time",
          badgeColor: AppColors.accent,
          onTap: () => setState(() => _currentIndex = 3), // Switch to Reports Tab
        ),
        _buildMenuCard(
          Icons.verified_user_rounded,
          "Verification",
          AppColors.skyBlue,
          badgeText: _isLoadingShop 
              ? "Loading..." 
              : (_myShop?.verificationStatus ?? "Unverified"),
          badgeColor: _isLoadingShop 
              ? AppColors.textMuted 
              : _getVerificationColor(_myShop?.verificationStatus),
          onTap: () async {
            final result = await Navigator.push(
              context, 
              MaterialPageRoute(
                builder: (context) => VerificationPage(
                  initialStatus: _myShop?.verificationStatus,
                  rejectedReason: _myShop?.verificationRejectedReason,
                  rejectedNotes: _myShop?.verificationRejectedNotes,
                ),
              ),
            );
            if (result == true) {
              _loadDashboardData();
            }
          },
        ),
        _buildMenuCard(
          Icons.star_rounded,
          "Customer Reviews",
          AppColors.citrusOrange,
          badgeText: "4.8 ★",
          badgeColor: AppColors.citrusOrange,
          onTap: () => _showReviewsBottomSheet(context),
        ),
        _buildMenuCard(
          Icons.account_balance_wallet_rounded,
          "Payments",
          AppColors.accent,
          badgeText: "₹${_revenue.toStringAsFixed(0)}",
          badgeColor: AppColors.freshGreen,
          onTap: () => _showPaymentsBottomSheet(context),
        ),
      ],
    );
  }

  Widget _buildMenuCard(IconData icon, String label, Color color, {String? badgeText, Color? badgeColor, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: AppShadows.soft,
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: color.withOpacity(0.08), shape: BoxShape.circle),
                    child: Icon(icon, size: 24, color: color),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            if (badgeText != null)
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (badgeColor ?? AppColors.primary).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: badgeColor ?? AppColors.primary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartAlertsSection(BuildContext context) {
    final lowStockItems = _products.where((p) => p.stockQuantity < 10).toList();
    final lowStockDesc = lowStockItems.isEmpty
        ? "All items in your inventory are well stocked!"
        : "${lowStockItems.take(3).map((p) => p.name).join(', ')}${lowStockItems.length > 3 ? ' and others' : ''} are running critically low in stock.";

    return Column(
      children: [
        _buildAlertCard(
          lowStockItems.isEmpty ? "Inventory Healthy" : "Low Stock Warning",
          lowStockDesc,
          lowStockItems.isEmpty ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
          lowStockItems.isEmpty ? AppColors.freshGreen : AppColors.error,
          actionLabel: lowStockItems.isEmpty ? null : "Restock Now",
          onTap: lowStockItems.isEmpty
              ? null
              : () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (context) => InventoryPage(shopId: _myShop?.id)));
                  _loadDashboardData();
                },
        ),
        const SizedBox(height: AppSpacing.sm),
        if (!_isLoadingShop) ...[
          if (_myShop?.verificationStatus == 'Pending')
            _buildAlertCard(
              "Profile Verification Under Review",
              "Your business registration documents are currently under review. This usually takes 24 hours.",
              Icons.hourglass_empty_rounded,
              AppColors.warning,
            )
          else if (_myShop?.verificationStatus == 'Rejected')
            _buildAlertCard(
              "Verification Rejected",
              "Your documents were rejected. Please click here to re-upload valid business credentials.",
              Icons.error_outline_rounded,
              AppColors.error,
              actionLabel: "Re-verify Profile",
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => VerificationPage(
                      initialStatus: _myShop?.verificationStatus,
                      rejectedReason: _myShop?.verificationRejectedReason,
                      rejectedNotes: _myShop?.verificationRejectedNotes,
                    ),
                  ),
                );
                if (result == true) {
                  _loadDashboardData();
                }
              },
            )
          else if (_myShop?.verificationStatus != 'Verified')
            _buildAlertCard(
              "Profile Verification Pending",
              "Complete your business registration process to unlock online payments & higher daily limits.",
              Icons.verified_user_outlined,
              AppColors.warning,
              actionLabel: "Verify Profile",
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => VerificationPage(
                      initialStatus: _myShop?.verificationStatus,
                      rejectedReason: _myShop?.verificationRejectedReason,
                      rejectedNotes: _myShop?.verificationRejectedNotes,
                    ),
                  ),
                );
                if (result == true) {
                  _loadDashboardData();
                }
              },
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (_orders.isNotEmpty) ...[
          _buildBestSellerAlert(),
        ],
      ],
    );
  }

  Widget _buildBestSellerAlert() {
    final Map<String, int> productSales = {};
    for (final order in _orders.where((o) => o.status == 'Delivered')) {
      for (final item in order.items) {
        productSales[item.name] = (productSales[item.name] ?? 0) + item.quantity;
      }
    }
    if (productSales.isEmpty) {
      return const SizedBox.shrink();
    }
    final sortedSales = productSales.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final bestSeller = sortedSales.first;

    return _buildAlertCard(
      "Best Seller Product",
      "${bestSeller.key} is your top-grossing item, generating ${bestSeller.value} units sold.",
      Icons.insights_rounded,
      AppColors.freshGreen,
    );
  }

  Widget _buildAlertCard(String title, String desc, IconData icon, Color color, {String? actionLabel, VoidCallback? onTap}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withOpacity(0.15), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary, height: 1.4),
                ),
                if (actionLabel != null && onTap != null) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onTap,
                    child: Row(
                      children: [
                        Text(
                          actionLabel,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: color),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded, color: color, size: 12),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivityTimeline() {
    final recentOrders = _orders.take(4).toList();
    if (recentOrders.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: AppShadows.soft,
        ),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Text("No recent activity", style: TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        children: List.generate(recentOrders.length * 2 - 1, (index) {
          if (index.isOdd) {
            return _buildActivityDivider();
          }
          final orderIndex = index ~/ 2;
          final order = recentOrders[orderIndex];
          final timeStr = _getFormattedTimeAgo(order.createdAt);
          final customerName = order.customerInfo?['name'] ?? 'Customer';
          
          return _buildActivityItem(
            "Order ${order.status}",
            "Order ID: ${order.id.substring(order.id.length - 6).toUpperCase()} from $customerName (${order.items.length} items)",
            timeStr,
            _getOrderStatusIcon(order.status),
            _getOrderStatusColor(order.status),
          );
        }),
      ),
    );
  }

  Widget _buildActivityItem(String title, String desc, String time, IconData icon, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        Text(
          time,
          style: const TextStyle(fontSize: 9, color: AppColors.textMuted, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget _buildActivityDivider() {
    return Container(
      height: 16,
      margin: const EdgeInsets.only(left: 16),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppColors.primaryLight, width: 2)),
      ),
    );
  }

  // --- TAB 1: ORDERS TAB ---
  Widget _buildFilterPills() {
    final filters = ['All', 'Pending', 'Dispatched', 'Delivered'];
    return Container(
      height: 38,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = _selectedStatusFilter == filter;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedStatusFilter = filter;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? AppColors.primary : AppColors.primaryLight,
                  width: 1.2,
                ),
              ),
              child: Center(
                child: Text(
                  filter,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOrdersTab() {
    final activeSource = _showDistributorOrders ? _distributorOrders : _orders;
    // Filter the orders based on selected filter
    final filteredOrders = activeSource.where((order) {
      if (_selectedStatusFilter == 'All') return true;
      if (_selectedStatusFilter == 'Pending') {
        return order.status == 'Placed' || order.status == 'Processing';
      }
      return order.status.toLowerCase() == _selectedStatusFilter.toLowerCase();
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => setState(() => _currentIndex = 0),
        ),
        title: Text(
          _showDistributorOrders ? "Distributor Orders" : "Incoming Orders",
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        actions: [
          if (_showDistributorOrders)
            TextButton.icon(
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const DistributorList()));
                _loadDashboardData();
              },
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18, color: AppColors.primary),
              label: const Text("Order Stock", style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadDashboardData,
          ),
        ],
      ),
      body: _isLoadingOrders
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      boxShadow: AppShadows.soft,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _showDistributorOrders = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: !_showDistributorOrders ? AppColors.primary : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppRadius.md),
                              ),
                              child: Text(
                                "Incoming (${_orders.length})",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: !_showDistributorOrders ? Colors.white : AppColors.textSecondary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _showDistributorOrders = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: _showDistributorOrders ? AppColors.primary : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppRadius.md),
                              ),
                              child: Text(
                                "Distributor (${_distributorOrders.length})",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _showDistributorOrders ? Colors.white : AppColors.textSecondary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildFilterPills(),
                  Expanded(
                    child: filteredOrders.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.shopping_bag_outlined, size: 48, color: AppColors.textMuted.withOpacity(0.5)),
                                const SizedBox(height: 16),
                                Text(
                                  _showDistributorOrders
                                      ? "No distributor orders placed yet"
                                      : "No $_selectedStatusFilter orders yet",
                                  style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.bold),
                                ),
                                if (_showDistributorOrders) ...[
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const DistributorList()));
                                      _loadDashboardData();
                                    },
                                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                                    label: const Text("Browse Stock Partners"),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : ListView.builder(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 100),
                            itemCount: filteredOrders.length,
                            itemBuilder: (context, index) {
                              if (_showDistributorOrders) {
                                return _buildPlacedDistributorOrderCard(filteredOrders[index]);
                              }
                              try {
                                final order = filteredOrders[index];
                                return _OrderCard(
                                  order: order,
                                  onUpdateStatus: _updateOrderStatus,
                                  onViewDetails: _showOrderDetailsDialog,
                                  formatTimeAgo: _getFormattedTimeAgo,
                                  getStatusColor: _getOrderStatusColor,
                                );
                              } catch (e, stack) {
                                debugPrint('ERROR rendering order card at index $index: $e\n$stack');
                                return Container(
                                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                                  padding: const EdgeInsets.all(AppSpacing.md),
                                  decoration: BoxDecoration(
                                    color: AppColors.error.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(AppRadius.lg),
                                    border: Border.all(color: AppColors.error.withOpacity(0.3)),
                                  ),
                                  child: Text(
                                    'Error rendering order: $e',
                                    style: const TextStyle(color: AppColors.error, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                );
                              }
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildPlacedDistributorOrderCard(OrderModel order) {
    final shortId = order.id.length > 6 ? order.id.substring(order.id.length - 6).toUpperCase() : order.id.toUpperCase();
    final statusColor = _getOrderStatusColor(order.status);
    final itemsSummary = order.items.map((it) => '${it.quantity}x ${it.name}').join(', ');

    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => OrderDetailsPage(order: order)),
        );
        _loadDashboardData();
      },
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
                  _getFormattedTimeAgo(order.createdAt),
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

  void _showOrderDetailsDialog(OrderModel order) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Order ID: ${order.id.substring(order.id.length - 6).toUpperCase()}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Items:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              ...order.items.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${item.name} x${item.quantity}', style: const TextStyle(fontSize: 13)),
                    Text('₹${(item.price * item.quantity).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
              )),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total Amount:', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('₹${order.totalAmount.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 15)),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Delivery Address:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              Text(
                order.deliveryAddress is Map 
                    ? '${order.deliveryAddress['street'] ?? ''}, ${order.deliveryAddress['city'] ?? ''}, ${order.deliveryAddress['state'] ?? ''} - ${order.deliveryAddress['zipCode'] ?? ''}'
                    : order.deliveryAddress?.toString() ?? 'No address provided',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              const Text('Customer Contact:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              Text('Name: ${order.customerInfo?['name'] ?? 'N/A'}', style: const TextStyle(fontSize: 13)),
              Text('Phone: ${order.customerInfo?['phone'] ?? 'N/A'}', style: const TextStyle(fontSize: 13)),
              Text('Email: ${order.customerInfo?['email'] ?? 'N/A'}', style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // --- TAB 4: PROFILE TAB ---
  Widget _buildProfileTab(BuildContext context, AuthController authController) {
    final user = authController.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => setState(() => _currentIndex = 0),
        ),
        title: const Text("Store Profile", style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            // User Avatar Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                boxShadow: AppShadows.soft,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      (user?.name.isNotEmpty == true ? user!.name.substring(0, 1) : 'M').toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.name ?? 'Merchant Name',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                        ),
                        Text(
                          user?.email ?? 'merchant@store.com',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            user?.role ?? 'Shopkeeper',
                            style: const TextStyle(color: AppColors.primary, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Business Setup Details Card
            _buildProfileSectionHeader("Business Details"),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                boxShadow: AppShadows.soft,
              ),
              child: Column(
                children: [
                  _buildProfileTile(Icons.storefront_rounded, "Store Name", _myShop?.name ?? user?.businessName ?? 'Merchant Agency'),
                  _buildProfileTile(Icons.category_rounded, "Category", _myShop?.category ?? "Grocery & Staples"),
                  _buildProfileTile(Icons.account_balance_rounded, "Settlement Account", "State Bank of India (•••• 5678)"),
                  _buildProfileTile(
                    Icons.phone_rounded,
                    "Contact Number",
                    (user?.phone != null && user!.phone.trim().isNotEmpty)
                        ? user.phone
                        : ((_myShop?.ownerPhone != null && _myShop!.ownerPhone!.trim().isNotEmpty)
                            ? _myShop!.ownerPhone!
                            : 'Not set'),
                    onEdit: () => _showEditPhoneBottomSheet(context, authController),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Settings Section
            _buildProfileSectionHeader("Settings"),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                boxShadow: AppShadows.soft,
              ),
              child: Column(
                children: [
                  _buildProfileSwitchTile(Icons.notifications_active_rounded, "App Alerts & Notifications"),
                  _buildProfileSwitchTile(Icons.fingerprint_rounded, "Biometric Authentication"),
                  _buildProfileNavigationTile(Icons.lock_outline_rounded, "Change Security PIN"),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Logout Action Card
            _buildProfileSectionHeader("Account Action"),
            const SizedBox(height: AppSpacing.sm),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                boxShadow: AppShadows.soft,
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        title: const Text('Log out of merchant account?'),
                        content: const Text(
                          'You will need to sign in with your email and password to manage your shop again.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Log Out'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await authController.logout();
                      if (mounted) {
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(builder: (_) => const WelcomeScreen()),
                          (route) => false,
                        );
                      }
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.logout_rounded, color: AppColors.error, size: 20),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Log Out Merchant Account',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: AppColors.error,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Sign out of this merchant session',
                                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 90),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileSectionHeader(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm, left: 6),
        child: Text(
          title,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textSecondary, letterSpacing: 0.8),
        ),
      ),
    );
  }

  Widget _buildProfileTile(IconData icon, String title, String val, {VoidCallback? onEdit}) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary, size: 20),
      title: Text(title, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(val, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
          if (onEdit != null) ...[
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 17, color: AppColors.textSecondary),
              onPressed: onEdit,
              tooltip: 'Edit $title',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
          ],
        ],
      ),
    );
  }

  void _showEditPhoneBottomSheet(BuildContext context, AuthController authController) {
    final currentPhone = (authController.currentUser?.phone ?? _myShop?.ownerPhone ?? '').trim();
    final digitsOnly = currentPhone.replaceFirst(RegExp(r'^\+91\s*'), '');
    final phoneController = TextEditingController(text: digitsOnly);
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
            left: 24,
            right: 24,
            top: 24,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Update Contact Number',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Enter your 10-digit business mobile number.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.phone_iphone_rounded, color: AppColors.primary),
                    prefixText: '+91 ',
                    hintText: 'Enter 10-digit number',
                    counterText: '',
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (val) {
                    final digits = (val ?? '').trim();
                    if (digits.isEmpty) return 'Please enter a phone number';
                    if (!RegExp(r'^\d{10}$').hasMatch(digits)) {
                      return 'Enter a valid 10-digit phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setSheetState(() => isSaving = true);
                          try {
                            await authController.updatePhone('+91 ${phoneController.text.trim()}');
                            if (!mounted) return;
                            if (sheetContext.mounted) Navigator.pop(sheetContext);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Contact number updated successfully!')),
                            );
                          } catch (e) {
                            if (!sheetContext.mounted) return;
                            setSheetState(() => isSaving = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Failed to update number: $e')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Save Contact Number', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileSwitchTile(IconData icon, String title) {
    bool isSwitched = true;
    return StatefulBuilder(
      builder: (context, setTileState) {
        return SwitchListTile(
          secondary: Icon(icon, color: AppColors.primary, size: 20),
          title: Text(title, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w500)),
          value: isSwitched,
          activeColor: AppColors.primary,
          onChanged: (bool value) {
            setTileState(() {
              isSwitched = value;
            });
          },
        );
      },
    );
  }

  Widget _buildProfileNavigationTile(IconData icon, String title) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary, size: 20),
      title: Text(title, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w500)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.textMuted, size: 14),
      onTap: () {},
    );
  }

  // --- GENERAL POPUPS/MODAL SHEETS ---
  void _showNotificationsBottomSheet(BuildContext context) {
    final notifications = _getNotifications();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: Text(
                "Notifications",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: notifications.map((n) {
                  return ListTile(
                    leading: Icon(Icons.notifications_active_rounded, color: n['unread'] ? AppColors.accent : AppColors.textMuted),
                    title: Text(n['title'], style: TextStyle(fontWeight: n['unread'] ? FontWeight.bold : FontWeight.normal, fontSize: 13)),
                    trailing: Text(n['time'], style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text("Dismiss All", style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showReviewsBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Customer Reviews (4.8 ★)", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.lg),
            _buildReviewItem("Sayan P.", "Fast dispatch and products were fresh. 5 stars!", "5.0 ★"),
            const Divider(),
            _buildReviewItem("Rohan S.", "Stock was accurate. Easy shopping flow.", "4.0 ★"),
            const Divider(),
            _buildReviewItem("Sneha K.", "Basmati rice is of exceptional quality.", "5.0 ★"),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewItem(String author, String review, String rating) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(author, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                const SizedBox(height: 2),
                Text(review, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(rating, style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  void _showPaymentsBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Settlement Ledger", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.lg),
            // Build settlements dynamically based on Delivered orders
            ..._orders.where((o) => o.status == 'Delivered').take(3).map((o) {
              return Column(
                children: [
                  _buildPaymentItem(
                    _getFormattedTimeAgo(o.createdAt),
                    "₹${o.totalAmount.toStringAsFixed(0)} settled",
                    "Completed",
                    AppColors.freshGreen,
                  ),
                  const Divider(),
                ],
              );
            }).toList(),
            if (_orders.where((o) => o.status == 'Delivered').isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text("No completed settlements yet.", style: TextStyle(color: AppColors.textSecondary)),
              ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentItem(String date, String amount, String status, Color statusColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 2),
              Text(amount, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
          Text(status, style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildActiveOfferCard() {
    final offer = _activeOffer;
    if (offer == null) return const SizedBox.shrink();
    final title = (offer['title'] ?? 'Store Offer').toString();
    final discount = (offer['discountPercent'] as num?)?.toDouble() ?? 0;
    final minOrder = (offer['minOrderAmount'] as num?)?.toDouble() ?? 0;
    final offerId = (offer['_id'] ?? offer['id'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.local_offer_rounded, color: AppColors.success, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "LIVE OFFER: $title",
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primary),
                ),
                const SizedBox(height: 2),
                Text(
                  "${discount.toStringAsFixed(discount % 1 == 0 ? 0 : 1)}% OFF${minOrder > 0 ? ' on orders above ₹${minOrder.toStringAsFixed(0)}' : ' on all orders'}",
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: offerId.isEmpty ? null : () => _deactivateOffer(offerId),
            child: const Text("End", style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _deactivateOffer(String offerId) async {
    try {
      final apiClient = context.read<ApiClient>();
      await apiClient.delete('/offers/$offerId');
      if (!mounted) return;
      setState(() {
        _activeOffer = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Store offer ended.")),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to end offer: $e")),
      );
    }
  }

  void _showCreateOfferBottomSheet(BuildContext context) {
    final TextEditingController offerName = TextEditingController();
    final TextEditingController discountVal = TextEditingController();
    final TextEditingController minOrderVal = TextEditingController();
    bool isSubmitting = false;
    String? validationError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: Text("Create Store Offer", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: offerName,
                decoration: const InputDecoration(
                  labelText: "Offer Name (e.g. Monsoon Special)",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: discountVal,
                decoration: const InputDecoration(
                  labelText: "Discount Percentage (1 - 90%)",
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: minOrderVal,
                decoration: const InputDecoration(
                  labelText: "Minimum Order Amount ₹ (Optional)",
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              if (validationError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(validationError!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: AppSpacing.lg),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final title = offerName.text.trim();
                        final discount = double.tryParse(discountVal.text.trim());
                        final minOrder = minOrderVal.text.trim().isEmpty
                            ? 0.0
                            : double.tryParse(minOrderVal.text.trim());

                        if (title.isEmpty) {
                          setSheetState(() => validationError = "Please enter an offer name.");
                          return;
                        }
                        if (discount == null || discount < 1 || discount > 90) {
                          setSheetState(() => validationError = "Discount must be between 1% and 90%.");
                          return;
                        }
                        if (minOrder == null || minOrder < 0) {
                          setSheetState(() => validationError = "Minimum order amount must be 0 or more.");
                          return;
                        }

                        setSheetState(() {
                          isSubmitting = true;
                          validationError = null;
                        });

                        try {
                          final apiClient = context.read<ApiClient>();
                          final created = await apiClient.post('/offers', {
                            'title': title,
                            'discountPercent': discount,
                            'minOrderAmount': minOrder,
                          });
                          if (!mounted) return;
                          setState(() {
                            _activeOffer = created is Map
                                ? Map<String, dynamic>.from(created)
                                : {'title': title, 'discountPercent': discount, 'minOrderAmount': minOrder, 'isActive': true};
                          });
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Offer '$title' (${discount.toStringAsFixed(0)}% OFF) is now live!")),
                          );
                        } catch (e) {
                          if (!sheetContext.mounted) return;
                          setSheetState(() {
                            isSubmitting = false;
                            validationError = "Failed to launch offer: $e";
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                child: isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text("Launch Offer", style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- BOTTOM NAVIGATION BAR ---
  Widget _buildBottomNavigationBar() {
    return FloatingPillNavBar(
      currentIndex: _currentIndex,
        onTabSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: const [
          NavBarItem(
            label: "Dashboard",
            selectedIcon: Icons.dashboard_rounded,
            unselectedIcon: Icons.dashboard_outlined,
          ),
          NavBarItem(
            label: "Orders",
            selectedIcon: Icons.receipt_long_rounded,
            unselectedIcon: Icons.receipt_long_outlined,
          ),
          NavBarItem(
            label: "Products",
            selectedIcon: Icons.inventory_2_rounded,
            unselectedIcon: Icons.inventory_2_outlined,
          ),
          NavBarItem(
            label: "Reports",
            selectedIcon: Icons.bar_chart_rounded,
            unselectedIcon: Icons.bar_chart_outlined,
          ),
          NavBarItem(
            label: "Profile",
            selectedIcon: Icons.person_rounded,
            unselectedIcon: Icons.person_outline_rounded,
          ),
        ],
    );
  }
}

class _OrderCard extends StatefulWidget {
  final OrderModel order;
  final Future<void> Function(String orderId, String nextStatus) onUpdateStatus;
  final void Function(OrderModel order) onViewDetails;
  final String Function(DateTime) formatTimeAgo;
  final Color Function(String) getStatusColor;

  const _OrderCard({
    required this.order,
    required this.onUpdateStatus,
    required this.onViewDetails,
    required this.formatTimeAgo,
    required this.getStatusColor,
  });

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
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
      case 'Placed': return Icons.shopping_bag_outlined;
      case 'Processing': return Icons.sync_rounded;
      case 'Dispatched': return Icons.local_shipping_outlined;
      case 'Delivered': return Icons.check_circle_outline_rounded;
      default: return Icons.info_outline;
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

    // Determine next action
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
              ? AppColors.citrusOrange.withOpacity(0.4)
              : AppColors.primaryLight.withOpacity(0.5),
          width: order.status == 'Placed' ? 1.5 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
            child: Row(
              children: [
                // Status icon circle
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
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
                              color: statusColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6, height: 6,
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

          // ── Summary row ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, size: 12, color: AppColors.textMuted),
                const SizedBox(width: 4),
                Text(
                  timeStr,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                const SizedBox(width: AppSpacing.md),
                Icon(Icons.shopping_basket_outlined, size: 12, color: AppColors.textMuted),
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

          // ── Primary Action Button (always visible) ───────────────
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
                    disabledBackgroundColor: actionColor.withOpacity(0.5),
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

          // ── Expandable Details Toggle ────────────────────────────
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

          // ── Expanded Content ─────────────────────────────────────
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
          // Customer & Delivery
          _buildSectionLabel('Customer & Delivery'),
          const SizedBox(height: 8),
          _buildInfoRow(Icons.person_outline_rounded, customerPhone.isNotEmpty ? customerPhone : 'No phone'),
          const SizedBox(height: 6),
          _buildInfoRow(Icons.email_outlined, customerEmail.isNotEmpty ? customerEmail : 'No email'),
          const SizedBox(height: 6),
          _buildInfoRow(Icons.location_on_outlined, _formatAddress(order.deliveryAddress)),
          const SizedBox(height: 16),

          // Items
          _buildSectionLabel('Items Ordered'),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryLight.withOpacity(0.25),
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

          // Full Receipt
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
