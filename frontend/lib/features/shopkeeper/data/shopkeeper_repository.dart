import '../../../core/network/api_client.dart';
import '../../orders/domain/order_model.dart';
import '../../shop/data/product_model.dart';
import '../../shop/data/shop_model.dart';

class ShopkeeperDashboardData {
  final ShopModel shop;
  final List<ProductModel> products;
  final List<OrderModel> incomingOrders;
  final List<OrderModel> distributorOrders;
  final Map<String, dynamic>? activeOffer;

  ShopkeeperDashboardData({
    required this.shop,
    required this.products,
    required this.incomingOrders,
    required this.distributorOrders,
    this.activeOffer,
  });
}

class ShopkeeperRepository {
  final ApiClient _apiClient;

  ShopkeeperRepository(this._apiClient);

  Future<ShopModel> fetchMyShop() async {
    final shopResponse = await _apiClient.get('/shops/my');
    return ShopModel.fromJson(Map<String, dynamic>.from(shopResponse));
  }

  Future<ShopkeeperDashboardData> loadDashboardData({ShopModel? existingShop}) async {
    final myShop = existingShop ?? await fetchMyShop();

    final productsFuture = _apiClient.get('/products?shopId=${myShop.id}&limit=100');
    final ordersFuture = _apiClient.get('/orders/my-shop');
    final offersFuture = _apiClient.get('/offers/my').catchError((_) => []);
    final myPlacedOrdersFuture = _apiClient.get('/orders/my').catchError((_) => []);

    final results = await Future.wait([
      productsFuture,
      ordersFuture,
      offersFuture,
      myPlacedOrdersFuture,
    ]);

    final productsResponse = results[0];
    final List<dynamic> productItems = productsResponse is Map
        ? (productsResponse['items'] as List? ?? [])
        : (productsResponse as List? ?? []);
    final products = productItems
        .map((e) => ProductModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final ordersResponse = results[1];
    final List<dynamic> orderItems = ordersResponse is List
        ? ordersResponse
        : (ordersResponse is Map ? (ordersResponse['items'] as List? ?? []) : []);
    final incomingOrders = orderItems
        .map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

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

    final placedResponse = results[3];
    final List<dynamic> placedItems = placedResponse is List
        ? placedResponse
        : (placedResponse is Map ? (placedResponse['items'] as List? ?? []) : []);
    final distributorOrders = placedItems
        .map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return ShopkeeperDashboardData(
      shop: myShop,
      products: products,
      incomingOrders: incomingOrders,
      distributorOrders: distributorOrders,
      activeOffer: activeOffer,
    );
  }

  Future<void> updateOrderStatus(String orderId, String nextStatus) async {
    await _apiClient.put('/orders/$orderId/status', {'status': nextStatus});
  }

  Future<void> updateShopStatus(String status) async {
    await _apiClient.put('/shops/my/status', {'status': status});
  }

  Future<Map<String, dynamic>> createOffer({
    required String title,
    required double discountPercent,
    required double minOrderAmount,
  }) async {
    final created = await _apiClient.post('/offers', {
      'title': title,
      'discountPercent': discountPercent,
      'minOrderAmount': minOrderAmount,
    });
    return created is Map
        ? Map<String, dynamic>.from(created)
        : {
            'title': title,
            'discountPercent': discountPercent,
            'minOrderAmount': minOrderAmount,
            'isActive': true,
          };
  }

  Future<void> deactivateOffer(String offerId) async {
    await _apiClient.delete('/offers/$offerId');
  }
}

