class CartItemModel {
  final String productId;
  final String name;
  final double price;
  final int quantity;

  CartItemModel({
    required this.productId,
    required this.name,
    required this.price,
    required this.quantity,
  });

  factory CartItemModel.fromJson(Map<String, dynamic> json) {
    return CartItemModel(
      productId: json['productId']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unknown Product',
      price: (json['price'] ?? 0.0).toDouble(),
      quantity: (json['quantity'] ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'productId': productId,
    'name': name,
    'price': price,
    'quantity': quantity,
  };
}

class AppliedOfferModel {
  final String shopId;
  final String title;
  final double discountPercent;
  final double discountAmount;

  AppliedOfferModel({
    required this.shopId,
    required this.title,
    required this.discountPercent,
    required this.discountAmount,
  });

  factory AppliedOfferModel.fromJson(Map<String, dynamic> json) {
    return AppliedOfferModel(
      shopId: json['shopId']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Store Offer',
      discountPercent: (json['discountPercent'] ?? 0).toDouble(),
      discountAmount: (json['discountAmount'] ?? 0).toDouble(),
    );
  }
}

class CartModel {
  final String userId;
  final List<CartItemModel> items;
  final double? _subtotal;
  final double discountAmount;
  final double? _totalAmount;
  final List<AppliedOfferModel> appliedOffers;

  CartModel({
    required this.userId,
    required this.items,
    double? subtotal,
    this.discountAmount = 0.0,
    double? totalAmount,
    this.appliedOffers = const [],
  })  : _subtotal = subtotal,
        _totalAmount = totalAmount;

  factory CartModel.fromJson(Map<String, dynamic> json) {
    return CartModel(
      userId: json['userId']?.toString() ?? '',
      items: (json['items'] as List?)
              ?.map((item) => CartItemModel.fromJson(Map<String, dynamic>.from(item)))
              .toList() ??
          [],
      subtotal: (json['subtotal'] as num?)?.toDouble(),
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (json['totalAmount'] as num?)?.toDouble(),
      appliedOffers: (json['appliedOffers'] as List?)
              ?.map((o) => AppliedOfferModel.fromJson(Map<String, dynamic>.from(o)))
              .toList() ??
          [],
    );
  }

  double get subtotal {
    return _subtotal ?? items.fold(0, (sum, item) => sum + (item.price * item.quantity));
  }

  double get totalAmount {
    return _totalAmount ?? (subtotal - discountAmount).clamp(0, double.infinity);
  }
}
