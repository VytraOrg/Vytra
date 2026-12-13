import { BadRequestException } from '@nestjs/common';
import { Types } from 'mongoose';
import { OrdersService } from './orders.service';

describe('OrdersService Checkout Flow', () => {
  const createSessionMock = () => ({
    startTransaction: jest.fn(),
    commitTransaction: jest.fn().mockResolvedValue(undefined),
    abortTransaction: jest.fn().mockResolvedValue(undefined),
    endSession: jest.fn(),
  });

  it('rejects checkout when cart is empty and aborts transaction', async () => {
    const session = createSessionMock();
    const mockConnection: any = { startSession: jest.fn().mockResolvedValue(session) };
    const mockCartService: any = {
      getCart: jest.fn().mockResolvedValue({ items: [] }),
    };

    const service = new OrdersService(
      {} as any,
      {} as any,
      {} as any,
      mockConnection,
      mockCartService,
      {} as any,
      {} as any,
    );

    await expect(service.createOrder(new Types.ObjectId().toString(), { street: 'Main' })).rejects.toThrow(
      BadRequestException,
    );
    expect(session.abortTransaction).toHaveBeenCalled();
    expect(session.endSession).toHaveBeenCalled();
  });

  it('creates order with offer discount, decrements stock, and clears cart', async () => {
    const session = createSessionMock();
    const userId = new Types.ObjectId().toString();
    const productId = new Types.ObjectId();

    const mockConnection: any = { startSession: jest.fn().mockResolvedValue(session) };
    const mockProductModel: any = {
      updateOne: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ modifiedCount: 1 }),
      }),
    };
    const savedOrder = { _id: new Types.ObjectId(), totalAmount: 180 };
    const mockOrderModel: any = jest.fn().mockImplementation((data) => ({
      ...data,
      save: jest.fn().mockResolvedValue(savedOrder),
    }));
    const mockUserModel: any = {
      findById: jest.fn().mockResolvedValue({ email: 'test@example.com', name: 'Test' }),
    };
    const mockCartService: any = {
      getCart: jest.fn().mockResolvedValue({
        items: [{ productId, name: 'Rice', price: 100, quantity: 2 }],
      }),
      calculateOfferDiscount: jest.fn().mockResolvedValue({
        subtotal: 200,
        discountAmount: 20,
        totalAmount: 180,
        appliedOffers: [{ shopId: 's1', title: '10% Off', discountPercent: 10, discountAmount: 20 }],
      }),
      clearCart: jest.fn().mockResolvedValue(undefined),
    };
    const mockMailService: any = {
      sendOrderConfirmation: jest.fn().mockResolvedValue(undefined),
    };

    const service = new OrdersService(
      mockOrderModel,
      mockProductModel,
      mockUserModel,
      mockConnection,
      mockCartService,
      {} as any,
      mockMailService,
    );

    const result = await service.createOrder(userId, { street: 'Main St' });
    expect(result).toBe(savedOrder);
    expect(mockOrderModel).toHaveBeenCalledWith(
      expect.objectContaining({
        subtotal: 200,
        discountAmount: 20,
        totalAmount: 180,
      }),
    );
    expect(mockCartService.clearCart).toHaveBeenCalledWith(userId, session);
    expect(session.commitTransaction).toHaveBeenCalled();
    expect(session.endSession).toHaveBeenCalled();
  });
});

