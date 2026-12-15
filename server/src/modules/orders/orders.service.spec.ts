import { Test, TestingModule } from '@nestjs/testing';
import { getConnectionToken, getModelToken } from '@nestjs/mongoose';
import { Types } from 'mongoose';
import { OrdersService } from './orders.service';
import { Order } from './schemas/order.schema';
import { Product } from '../products/schemas/product.schema';
import { User } from '../users/schemas/user.schema';
import { CartService } from '../cart/cart.service';
import { ShopsService } from '../shops/shops.service';
import { MailService } from '../mail/mail.service';

describe('OrdersService', () => {
  let service: OrdersService;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        OrdersService,
        { provide: getModelToken(Order.name), useValue: {} },
        { provide: getModelToken(Product.name), useValue: {} },
        { provide: getModelToken(User.name), useValue: {} },
        { provide: getConnectionToken(), useValue: {} },
        { provide: CartService, useValue: {} },
        { provide: ShopsService, useValue: {} },
        { provide: MailService, useValue: {} },
      ],
    }).compile();

    service = module.get<OrdersService>(OrdersService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  it('updateOrderStatus matches both string and ObjectId variants for shop and productId', async () => {
    const orderId = new Types.ObjectId().toString();
    const shopId = new Types.ObjectId();
    const productId = new Types.ObjectId();
    const ownerId = new Types.ObjectId().toString();
    const updatedOrder = { _id: orderId, status: 'Processing', userId: null };

    const mockOrderModel: any = {
      findById: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            _id: orderId,
            items: [{ productId }],
          }),
        }),
      }),
      findByIdAndUpdate: jest.fn().mockReturnValue({
        populate: jest.fn().mockResolvedValue(updatedOrder),
      }),
    };

    const mockProductModel: any = {
      exists: jest.fn().mockResolvedValue({ _id: productId }),
    };

    const mockShopsService: any = {
      findByOwner: jest.fn().mockResolvedValue({ _id: shopId }),
    };

    const ordersService = new OrdersService(
      mockOrderModel,
      mockProductModel,
      {} as any,
      {} as any,
      {} as any,
      mockShopsService,
      {} as any,
    );

    const result = await ordersService.updateOrderStatus(orderId, 'Processing', ownerId, 'Shopkeeper');

    expect(result).toBe(updatedOrder);
    expect(mockShopsService.findByOwner).toHaveBeenCalledWith(ownerId);
    expect(mockProductModel.exists).toHaveBeenCalledWith({
      _id: { $in: [productId.toString(), productId] },
      shop: { $in: [shopId.toString(), shopId] },
    });
  });
});
