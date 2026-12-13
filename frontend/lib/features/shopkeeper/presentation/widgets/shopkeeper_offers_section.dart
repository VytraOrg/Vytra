import 'package:flutter/material.dart';
import '../../../../core/design_system.dart';
import '../../data/shopkeeper_repository.dart';

class ActiveOfferCard extends StatelessWidget {
  final Map<String, dynamic> offer;
  final VoidCallback? onDeactivate;

  const ActiveOfferCard({
    super.key,
    required this.offer,
    this.onDeactivate,
  });

  @override
  Widget build(BuildContext context) {
    final title = (offer['title'] ?? 'Store Offer').toString();
    final discount = (offer['discountPercent'] as num?)?.toDouble() ?? 0;
    final minOrder = (offer['minOrderAmount'] as num?)?.toDouble() ?? 0;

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
            onPressed: onDeactivate,
            child: const Text("End", style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

void showCreateOfferBottomSheet(
  BuildContext context, {
  required ShopkeeperRepository repository,
  required void Function(Map<String, dynamic> createdOffer) onOfferCreated,
}) {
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
                        final created = await repository.createOffer(
                          title: title,
                          discountPercent: discount,
                          minOrderAmount: minOrder,
                        );
                        onOfferCreated(created);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Offer '$title' (${discount.toStringAsFixed(0)}% OFF) is now live!")),
                          );
                        }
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

