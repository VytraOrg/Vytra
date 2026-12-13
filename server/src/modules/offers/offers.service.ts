import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { Offer, OfferDocument } from './schemas/offer.schema';
import { Shop, ShopDocument } from '../shops/schemas/shop.schema';
import { CreateOfferDto } from './dto/create-offer.dto';

@Injectable()
export class OffersService {
  constructor(
    @InjectModel(Offer.name) private offerModel: Model<OfferDocument>,
    @InjectModel(Shop.name) private shopModel: Model<ShopDocument>,
  ) {}

  private async getOwnerShop(ownerId: string): Promise<ShopDocument> {
    const shop = await this.shopModel.findOne({ owner: new Types.ObjectId(ownerId) });
    if (!shop) {
      throw new NotFoundException('Shop not found for this owner');
    }
    return shop;
  }

  async createOffer(ownerId: string, dto: CreateOfferDto): Promise<OfferDocument> {
    const shop = await this.getOwnerShop(ownerId);

    // Keep at most one active store-wide offer at a time so discounts don't stack unexpectedly.
    await this.offerModel.updateMany(
      { shopId: shop._id, isActive: true },
      { $set: { isActive: false } },
    );

    const offer = new this.offerModel({
      shopId: shop._id,
      title: dto.title.trim(),
      discountPercent: dto.discountPercent,
      minOrderAmount: dto.minOrderAmount ?? 0,
      isActive: true,
    });

    return offer.save();
  }

  async getMyOffers(ownerId: string): Promise<OfferDocument[]> {
    const shop = await this.getOwnerShop(ownerId);
    return this.offerModel
      .find({ shopId: shop._id })
      .sort({ isActive: -1, createdAt: -1 })
      .limit(20)
      .exec();
  }

  async deactivateOffer(ownerId: string, offerId: string): Promise<OfferDocument> {
    const shop = await this.getOwnerShop(ownerId);
    const updated = await this.offerModel.findOneAndUpdate(
      { _id: new Types.ObjectId(offerId), shopId: shop._id },
      { $set: { isActive: false } },
      { new: true },
    );
    if (!updated) {
      throw new NotFoundException('Offer not found');
    }
    return updated;
  }

  async getActiveOffersByShopIds(shopIds: Types.ObjectId[]): Promise<Map<string, OfferDocument>> {
    const map = new Map<string, OfferDocument>();
    if (shopIds.length === 0) return map;

    const offers = await this.offerModel
      .find({ shopId: { $in: shopIds }, isActive: true })
      .sort({ createdAt: -1 })
      .exec();

    for (const offer of offers) {
      const key = offer.shopId.toString();
      if (!map.has(key)) {
        map.set(key, offer);
      }
    }
    return map;
  }

  async getAllActiveOffers(): Promise<OfferDocument[]> {
    return this.offerModel
      .find({ isActive: true })
      .populate('shopId', 'name category imageUrl address')
      .sort({ createdAt: -1 })
      .limit(50)
      .exec();
  }
}

