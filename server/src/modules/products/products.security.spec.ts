import { ForbiddenException } from '@nestjs/common';
import { Types } from 'mongoose';
import { ProductsService } from './products.service';
import { OrdersService } from '../orders/orders.service';

describe('Ownership Security Checks (IDOR Prevention)', () => {
  it('ProductsService blocks non-owner shopkeeper from updating another shop product', async () => {
    const productShopId = new Types.ObjectId();
    const ownerId = new Types.ObjectId().toString();
    const attackerId = new Types.ObjectId().toString();

    const mockProductModel: any = {
      findById: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue({ _id: new Types.ObjectId(), shop: productShopId }),
          }),
        }),
      }),
    };

    const mockShopModel: any = {
      findById: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue({ _id: productShopId, owner: new Types.ObjectId(ownerId) }),
          }),
        }),
      }),
    };

    const service = new ProductsService(
      mockProductModel,
      { delete: jest.fn(), clearPattern: jest.fn() } as any,
      {} as any,
      {} as any,
      mockShopModel,
    );

    await expect(
      service.update(new Types.ObjectId().toString(), { price: 1 }, attackerId, 'Shopkeeper'),
    ).rejects.toThrow(ForbiddenException);

    await expect(
      service.remove(new Types.ObjectId().toString(), attackerId, 'Shopkeeper'),
    ).rejects.toThrow(ForbiddenException);
  });

  it('OrdersService blocks non-owner shopkeeper from updating another shop order status', async () => {
    const orderId = new Types.ObjectId().toString();
    const shopId = new Types.ObjectId();
    const attackerId = new Types.ObjectId().toString();

    const mockOrderModel: any = {
      findById: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            _id: orderId,
            items: [{ productId: new Types.ObjectId() }],
          }),
        }),
      }),
    };

    const mockProductModel: any = {
      exists: jest.fn().mockResolvedValue(null),
    };

    const mockShopsService: any = {
      findByOwner: jest.fn().mockResolvedValue({ _id: shopId }),
    };

    const service = new OrdersService(
      mockOrderModel,
      mockProductModel,
      {} as any,
      {} as any,
      {} as any,
      mockShopsService,
      {} as any,
    );

    await expect(
      service.updateOrderStatus(orderId, 'Delivered', attackerId, 'Shopkeeper'),
    ).rejects.toThrow(ForbiddenException);
  });
});

