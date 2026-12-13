import '../domain/entities/shop_entity.dart';

class ShopModel extends Shop {
  ShopModel({
    required super.id,
    required super.name,
    required super.category,
    required super.shopType,
    super.description,
    super.imageUrl,
    super.rating,
    super.totalReviews,
    super.status,
    super.verificationStatus,
    super.gstCertificateUrl,
    super.tradeLicenseUrl,
    super.verificationRejectedReason,
    super.verificationRejectedNotes,
    super.verificationNotes,
    super.ownerName,
    super.ownerPhone,
    super.address,
    super.district,
    super.state,
    super.pincode,
    super.gstNumber,
    super.tradeLicenseNumber,
    super.latitude,
    super.longitude,
    super.distanceKm,
    super.activeOffer,
  });

  factory ShopModel.fromJson(Map<String, dynamic> json) {
    double? lat;
    double? lng;
    if (json['location'] != null && json['location']['coordinates'] != null) {
      final coords = json['location']['coordinates'] as List;
      if (coords.length >= 2) {
        lng = (coords[0] as num).toDouble();
        lat = (coords[1] as num).toDouble();
      }
    }

    return ShopModel(
      id: json['_id'] ?? json['id'] ?? '',
      name: json['name'] ?? '',
      category: json['category'] ?? 'Retail',
      shopType: json['shopType'] ?? 'Retailer',
      description: json['description'],
      imageUrl: json['imageUrl'],
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      totalReviews: (json['totalReviews'] as num?)?.toInt() ?? 0,
      status: json['status'] ?? 'Open',
      verificationStatus: json['verificationStatus'] ?? 'Unverified',
      gstCertificateUrl: json['gstCertificateUrl'],
      tradeLicenseUrl: json['tradeLicenseUrl'],
      verificationRejectedReason: json['verificationRejectedReason'],
      verificationRejectedNotes: json['verificationRejectedNotes'],
      verificationNotes: json['verificationNotes'],
      ownerName: json['ownerName'],
      ownerPhone: json['ownerPhone'],
      address: json['address'],
      district: json['district'],
      state: json['state'],
      pincode: json['pincode'],
      gstNumber: json['gstNumber'],
      tradeLicenseNumber: json['tradeLicenseNumber'],
      latitude: lat,
      longitude: lng,
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      activeOffer: json['activeOffer'] is Map
          ? ShopOffer.fromJson(Map<String, dynamic>.from(json['activeOffer']))
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'shopType': shopType,
    'description': description,
    'imageUrl': imageUrl,
    'rating': rating,
    'totalReviews': totalReviews,
    'status': status,
    'verificationStatus': verificationStatus,
    'gstCertificateUrl': gstCertificateUrl,
    'tradeLicenseUrl': tradeLicenseUrl,
    'verificationRejectedReason': verificationRejectedReason,
    'verificationRejectedNotes': verificationRejectedNotes,
    'verificationNotes': verificationNotes,
    'ownerName': ownerName,
    'ownerPhone': ownerPhone,
    'address': address,
    'district': district,
    'state': state,
    'pincode': pincode,
    'gstNumber': gstNumber,
    'tradeLicenseNumber': tradeLicenseNumber,
    'activeOffer': activeOffer?.toJson(),
    'location': {
      'type': 'Point',
      'coordinates': [longitude ?? 0.0, latitude ?? 0.0]
    }
  };
}
