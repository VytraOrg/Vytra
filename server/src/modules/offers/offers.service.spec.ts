import { Types } from 'mongoose';
import { OffersService } from './offers.service';
import { CartService } from '../cart/cart.service';

describe('OffersService & Cart Discount Calculation', () => {
  it('createOffer deactivates previous active offers and creates a new active offer', async () => {
    const shopId = new Types.ObjectId();
    const ownerId = new Types.ObjectId().toString();
    const updateMany = jest.fn().mockResolvedValue({ modifiedCount: 1 });
    const save = jest.fn().mockImplementation(function (this: any) {
      return Promise.resolve({ ...this, _id: new Types.ObjectId() });
    });

    const mockOfferModel: any = jest.fn().mockImplementation((data) => ({
      ...data,
      save,
    }));
    mockOfferModel.updateMany = updateMany;

    const mockShopModel: any = {
      findOne: jest.fn().mockResolvedValue({ _id: shopId }),
    };

    const service = new OffersService(mockOfferModel, mockShopModel);
    const created = await service.createOffer(ownerId, {
      title: 'Monsoon Special',
      discountPercent: 15,
      minOrderAmount: 100,
    });

    expect(updateMany).toHaveBeenCalledWith(
      { shopId, isActive: true },
      { $set: { isActive: false } },
    );
    expect(save).toHaveBeenCalled();
    expect(created.title).toBe('Monsoon Special');
    expect(created.discountPercent).toBe(15);
    expect(created.isActive).toBe(true);
  });

  it('calculateOfferDiscount applies active offer when shop subtotal meets minOrderAmount', async () => {
    const shopId = new Types.ObjectId();
    const productId = new Types.ObjectId();

    const mockProductModel: any = {
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          session: jest.fn().mockReturnValue({
            lean: jest.fn().mockReturnValue({
              exec: jest.fn().mockResolvedValue([{ _id: productId, shop: shopId }]),
            }),
          }),
        }),
      }),
    };

    const mockOffersService: any = {
      getActiveOffersByShopIds: jest.fn().mockResolvedValue(
        new Map([
          [
            shopId.toString(),
            {
              title: 'Festive 10%',
              discountPercent: 10,
              minOrderAmount: 100,
            },
          ],
        ]),
      ),
    };

    const cartService = new CartService({} as any, mockProductModel, mockOffersService);

    const eligible = await cartService.calculateOfferDiscount([
      { productId, price: 150, quantity: 2 },
    ]);
    expect(eligible.subtotal).toBe(300);
    expect(eligible.discountAmount).toBe(30);
    expect(eligible.totalAmount).toBe(270);
    expect(eligible.appliedOffers).toHaveLength(1);
    expect(eligible.appliedOffers[0].title).toBe('Festive 10%');

    const belowMin = await cartService.calculateOfferDiscount([
      { productId, price: 40, quantity: 2 },
    ]);
    expect(belowMin.subtotal).toBe(80);
    expect(belowMin.discountAmount).toBe(0);
    expect(belowMin.totalAmount).toBe(80);
    expect(belowMin.appliedOffers).toHaveLength(0);
  });
});

