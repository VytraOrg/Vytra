import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { Shop, ShopDocument } from './schemas/shop.schema';
import { User, UserDocument } from '../users/schemas/user.schema';
import { CreateShopDto } from './dto/create-shop.dto';
import { SubmitVerificationDto } from './dto/submit-verification.dto';
import { OffersService } from '../offers/offers.service';
import { toObjectIdVariants } from '../../common/utils/object-id.util';

@Injectable()
export class ShopsService {
  constructor(
    @InjectModel(Shop.name) private shopModel: Model<ShopDocument>,
    @InjectModel(User.name) private userModel: Model<UserDocument>,
    @Optional() private readonly offersService?: OffersService,
  ) {}

  async findAll() {
    return this.shopModel.find().exec();
  }

  private getCategoryRegex(cat: string): RegExp | null {
    const c = cat.toLowerCase().trim();
    if (!c || c === 'all') return null;

    if (c === 'staples') {
      return /staple|grocery|grain|general|retail|supermarket/i;
    }
    if (c === 'dairy') {
      return /dairy|milk|bakery|grocery|general|supermarket/i;
    }
    if (c === 'veggies') {
      return /veggie|vegetable|fruit|fresh|grocery|supermarket/i;
    }
    if (c === 'snacks') {
      return /snack|bakery|confectionery|grocery|general|supermarket|retail/i;
    }
    if (c === 'household') {
      return /household|cleaning|pharmacy|general|supermarket|grocery/i;
    }

    return new RegExp(cat.replace(/[-[\]{}()*+?.,\\^$|#\s]/g, '\\$&'), 'i');
  }

  async findFiltered(
    category?: string,
    shopType?: string,
    search?: string,
    lat?: number,
    lng?: number,
    maxDistanceKm: number = 50,
  ) {
    const filter: any = { status: 'Open' };
    if (category && category !== 'All') {
      const catRegex = this.getCategoryRegex(category);
      if (catRegex) {
        filter.$or = [
          { category: { $regex: catRegex } },
          { name: { $regex: catRegex } },
          { description: { $regex: catRegex } },
        ];
      }
    }
    if (shopType) filter.shopType = shopType;
    if (search && search.trim()) {
      const tokens = search.trim().split(/\s+/).filter((t) => t.length > 0);
      filter.$and = tokens.map((token) => {
        const escaped = token.replace(/[-[\]{}()*+?.,\\^$|#\s]/g, '\\$&');
        return {
          $or: [
            { name: { $regex: escaped, $options: 'i' } },
            { category: { $regex: escaped, $options: 'i' } },
            { address: { $regex: escaped, $options: 'i' } },
            { description: { $regex: escaped, $options: 'i' } },
          ],
        };
      });
    }

    if (lat !== undefined && lng !== undefined && !isNaN(Number(lat)) && !isNaN(Number(lng))) {
      const latitude = Number(lat);
      const longitude = Number(lng);

      const pipeline: any[] = [
        {
          $geoNear: {
            near: { type: 'Point', coordinates: [longitude, latitude] },
            distanceField: 'distanceMeters',
            maxDistance: maxDistanceKm * 1000,
            spherical: true,
            query: filter,
          },
        },
        {
          $addFields: {
            distanceKm: { $round: [{ $divide: ['$distanceMeters', 1000] }, 1] },
          },
        },
        { $limit: 50 },
      ];
      const shops = await this.shopModel.aggregate(pipeline).exec();
      return this.attachActiveOffers(shops);
    }

    const shops = await this.shopModel.find(filter).sort({ createdAt: -1 }).lean().exec();
    return this.attachActiveOffers(shops);
  }

  private async attachActiveOffers(shops: any[]) {
    if (!this.offersService || shops.length === 0) return shops;
    const shopIds = shops
      .map((s) => s._id)
      .filter(Boolean)
      .map((id) => (id instanceof Types.ObjectId ? id : new Types.ObjectId(id.toString())));
    const offerMap = await this.offersService.getActiveOffersByShopIds(shopIds);

    return shops.map((shop) => {
      const offer = offerMap.get(shop._id.toString());
      return {
        ...shop,
        activeOffer: offer
          ? {
              _id: offer._id,
              title: offer.title,
              discountPercent: offer.discountPercent,
              minOrderAmount: offer.minOrderAmount,
            }
          : null,
      };
    });
  }

  async findOne(id: string) {
    const shop = await this.shopModel.findById(id).exec();
    if (!shop) throw new NotFoundException('Shop not found');
    return shop;
  }

  async create(createShopDto: CreateShopDto) {
    const shop = new this.shopModel(createShopDto);
    return shop.save();
  }

  async findByOwner(ownerId: string | Types.ObjectId) {
    const ownerVariants = toObjectIdVariants(ownerId);
    if (ownerVariants.length === 0) return null;
    return this.shopModel.findOne({ owner: { $in: ownerVariants } }).exec();
  }

  async verifyShop(ownerId: string, gstCertificateUrl: string, tradeLicenseUrl: string) {
    const shop = await this.findByOwner(ownerId);
    if (!shop) throw new NotFoundException('Shop not found');
    shop.gstCertificateUrl = gstCertificateUrl;
    shop.tradeLicenseUrl = tradeLicenseUrl;
    shop.verificationStatus = 'Pending';
    return shop.save();
  }

  async submitVerification(
    ownerId: string,
    dto: SubmitVerificationDto,
    urls: { gstCertificateUrl: string; tradeLicenseUrl: string; shopImageUrl: string },
  ) {
    let shop = await this.findByOwner(ownerId);
    if (!shop) {
      shop = new this.shopModel({
        owner: toObjectIdVariants(ownerId).pop() ?? ownerId,
        shopType: 'Retailer', // default
      });
    }

    // Merge details
    shop.name = dto.name;
    shop.category = dto.category;
    shop.description = dto.description;
    shop.ownerName = dto.ownerName;
    shop.ownerPhone = dto.ownerPhone;
    shop.address = dto.address;
    shop.district = dto.district;
    shop.state = dto.state;
    shop.pincode = dto.pincode;
    shop.gstNumber = dto.gstNumber;
    shop.tradeLicenseNumber = dto.tradeLicenseNumber;

    if (dto.latitude && dto.longitude) {
      shop.location = {
        type: 'Point',
        coordinates: [parseFloat(dto.longitude), parseFloat(dto.latitude)],
      };
    }

    // Merge documents
    shop.gstCertificateUrl = urls.gstCertificateUrl;
    shop.tradeLicenseUrl = urls.tradeLicenseUrl;
    shop.imageUrl = urls.shopImageUrl;

    // Transition state
    shop.verificationStatus = 'Pending';

    // Clear previous rejection details
    shop.verificationRejectedReason = undefined;
    shop.verificationRejectedNotes = undefined;
    shop.verificationNotes = undefined;
    shop.changesRequestedDetails = undefined;

    // Also update User profile
    await this.userModel.findByIdAndUpdate(ownerId, {
      name: dto.ownerName,
      phone: dto.ownerPhone,
    }).exec();

    return shop.save();
  }

  async findAllAdmin() {
    return this.shopModel.find().populate('owner', 'name email').exec();
  }

  async updateVerificationStatus(id: string, status: string, reason?: string, notes?: string) {
    const shop = await this.shopModel.findById(id).exec();
    if (!shop) throw new NotFoundException('Shop not found');
    shop.verificationStatus = status;
    if (status === 'Rejected') {
      shop.verificationRejectedReason = reason;
      shop.verificationRejectedNotes = notes;
    } else if (status === 'Changes Requested') {
      shop.changesRequestedDetails = notes;
    } else {
      shop.verificationRejectedReason = undefined;
      shop.verificationRejectedNotes = undefined;
      shop.changesRequestedDetails = undefined;
    }
    if (notes) {
      shop.verificationNotes = notes;
    }
    return shop.save();
  }

  async updateStatus(ownerId: string, status: string) {
    const shop = await this.findByOwner(ownerId);
    if (!shop) throw new NotFoundException('Shop not found');
    shop.status = status;
    return shop.save();
  }

  async fixStatus() {
    const updateResult = await this.shopModel.updateMany(
      { status: { $exists: false } },
      { $set: { status: 'Open' } }
    );
    const ensureResult = await this.shopModel.updateMany(
      { status: { $nin: ['Open', 'Closed'] } },
      { $set: { status: 'Open' } }
    );
    const shops = await this.shopModel.find().exec();
    return {
      updatedMissing: updateResult.modifiedCount,
      enforcedOpen: ensureResult.modifiedCount,
      totalShops: shops.length,
      shops: shops.map(s => ({ id: s._id, name: s.name, status: s.status }))
    };
  }
}
