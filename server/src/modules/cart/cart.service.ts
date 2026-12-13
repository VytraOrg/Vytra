import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { Cart, CartDocument } from './schemas/cart.schema';
import { Product, ProductDocument } from '../products/schemas/product.schema';
import { OffersService } from '../offers/offers.service';

export interface AppliedOfferSummary {
  shopId: string;
  title: string;
  discountPercent: number;
  discountAmount: number;
}

@Injectable()
export class CartService {
  constructor(
    @InjectModel(Cart.name) private cartModel: Model<CartDocument>,
    @InjectModel(Product.name) private productModel: Model<ProductDocument>,
    @Optional() private readonly offersService?: OffersService,
  ) {}

  async getCart(userId: string, session?: any) {
    const userObjId = new Types.ObjectId(userId);
    let cart = await this.cartModel.findOne({ userId: userObjId }).session(session);
    if (!cart) {
      cart = new this.cartModel({ userId: userObjId, items: [] });
      await cart.save({ session });
      return cart;
    }
    return this.deduplicateCart(cart);
  }

  async addItem(userId: string, productId: string, quantity: number) {
    const product = await this.productModel.findById(productId);
    if (!product) throw new NotFoundException('Product not found');

    const userObjId = new Types.ObjectId(userId);
    const productObjId = new Types.ObjectId(productId);

    // Ensure cart exists
    await this.getCart(userId);

    // Handle decrement
    if (quantity < 0) {
      const updated = await this.cartModel.findOneAndUpdate(
        { userId: userObjId, 'items.productId': productObjId },
        { $inc: { 'items.$.quantity': quantity } },
        { new: true },
      );

      if (updated) {
        // Automatically remove any item whose quantity is 0 or negative
        const cleaned = await this.cartModel.findOneAndUpdate(
          { userId: userObjId },
          { $pull: { items: { quantity: { $lte: 0 } } } as any },
          { new: true },
        );
        return cleaned || updated;
      }
      return this.getCart(userId);
    }

    // Atomic Step 1: Increment if product already in cart
    const updated = await this.cartModel.findOneAndUpdate(
      { userId: userObjId, 'items.productId': productObjId },
      { $inc: { 'items.$.quantity': quantity } },
      { new: true },
    );

    if (updated) {
      return this.deduplicateCart(updated);
    }

    // Atomic Step 2: Push new item only if it does NOT already exist
    const pushed = await this.cartModel.findOneAndUpdate(
      { userId: userObjId, 'items.productId': { $ne: productObjId } },
      {
        $push: {
          items: {
            productId: productObjId,
            name: product.name,
            price: product.price,
            quantity,
          },
        },
      },
      { new: true },
    );

    if (pushed) {
      return pushed;
    }

    // Fallback: If a concurrent request inserted the item in between, increment it
    const fallbackUpdated = await this.cartModel.findOneAndUpdate(
      { userId: userObjId, 'items.productId': productObjId },
      { $inc: { 'items.$.quantity': quantity } },
      { new: true },
    );

    return fallbackUpdated || (await this.getCart(userId));
  }

  async removeItem(userId: string, productId: string) {
    const userObjId = new Types.ObjectId(userId);
    const productObjId = new Types.ObjectId(productId);
    const cart = await this.cartModel.findOneAndUpdate(
      { userId: userObjId },
      { $pull: { items: { productId: productObjId } } as any },
      { new: true },
    );
    return cart || (await this.getCart(userId));
  }

  async clearCart(userId: string, session?: any) {
    const userObjId = new Types.ObjectId(userId);
    const cart = await this.cartModel.findOneAndUpdate(
      { userId: userObjId },
      { $set: { items: [] } },
      { new: true, session },
    );
    return cart || (await this.getCart(userId, session));
  }

  private async deduplicateCart(cart: CartDocument): Promise<CartDocument> {
    if (!cart.items || cart.items.length <= 1) return cart;

    const seen = new Map<string, any>();
    let hasDuplicates = false;

    for (const item of cart.items) {
      const pId = item.productId.toString();
      if (seen.has(pId)) {
        hasDuplicates = true;
        seen.get(pId).quantity += item.quantity;
      } else {
        seen.set(pId, {
          productId: item.productId,
          name: item.name,
          price: item.price,
          quantity: item.quantity,
        });
      }
    }

    if (hasDuplicates) {
      cart.items = Array.from(seen.values()) as any;
      return cart.save();
    }

    return cart;
  }

  async calculateOfferDiscount(
    items: Array<{ productId: Types.ObjectId; price: number; quantity: number }>,
    session?: any,
  ): Promise<{
    subtotal: number;
    discountAmount: number;
    totalAmount: number;
    appliedOffers: AppliedOfferSummary[];
  }> {
    const subtotal =
      Math.round(items.reduce((sum, item) => sum + item.price * item.quantity, 0) * 100) / 100;

    if (!this.offersService || items.length === 0) {
      return { subtotal, discountAmount: 0, totalAmount: subtotal, appliedOffers: [] };
    }

    const productIds = items.map((i) => i.productId);
    const products = await this.productModel
      .find({ _id: { $in: productIds } })
      .select('_id shop')
      .session(session || null)
      .lean()
      .exec();

    const productShopMap = new Map<string, Types.ObjectId>();
    for (const p of products) {
      if (p.shop) {
        productShopMap.set(p._id.toString(), p.shop as Types.ObjectId);
      }
    }

    const shopSubtotals = new Map<string, { shopObjId: Types.ObjectId; amount: number }>();
    for (const item of items) {
      const shopObjId = productShopMap.get(item.productId.toString());
      if (!shopObjId) continue;
      const key = shopObjId.toString();
      const entry = shopSubtotals.get(key) || { shopObjId, amount: 0 };
      entry.amount += item.price * item.quantity;
      shopSubtotals.set(key, entry);
    }

    const offerMap = await this.offersService.getActiveOffersByShopIds(
      Array.from(shopSubtotals.values()).map((v) => v.shopObjId),
    );

    let discountAmount = 0;
    const appliedOffers: AppliedOfferSummary[] = [];

    for (const [shopId, entry] of shopSubtotals.entries()) {
      const offer = offerMap.get(shopId);
      if (!offer) continue;
      if (entry.amount < (offer.minOrderAmount || 0)) continue;

      const shopDiscount = Math.round(entry.amount * (offer.discountPercent / 100) * 100) / 100;
      if (shopDiscount > 0) {
        discountAmount += shopDiscount;
        appliedOffers.push({
          shopId,
          title: offer.title,
          discountPercent: offer.discountPercent,
          discountAmount: shopDiscount,
        });
      }
    }

    discountAmount = Math.round(discountAmount * 100) / 100;
    const totalAmount = Math.max(0, Math.round((subtotal - discountAmount) * 100) / 100);

    return { subtotal, discountAmount, totalAmount, appliedOffers };
  }

  async enrichCartWithOffers(cart: CartDocument) {
    const plain = typeof cart.toObject === 'function' ? cart.toObject() : cart;
    const pricing = await this.calculateOfferDiscount(plain.items || []);
    return {
      ...plain,
      ...pricing,
    };
  }
}
